import BackgroundTasks
import Flutter
import ImageIO
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Native services behind the `easymam/platform` channel (see lib/platform/platform_services.dart):
/// importing from Photos, the Files app, drag and drop and "Open in"; sharing; storage and
/// device facts; keeping analysis going in the background (BGContinuedProcessingTask).
///
/// Everything imported is copied into Documents/Imported, which the Files app shows under
/// "Easy MAM AI", so items stay available whatever happens to the original.
final class PlatformServices: NSObject, FlutterPlugin {
  static let shared = PlatformServices()

  private var channel: FlutterMethodChannel?
  private weak var registrar: FlutterPluginRegistrar?
  private var pendingPick: FlutterResult?
  private var mediaExtensions: Set<String> = []
  private var openedBeforeReady: [URL] = []
  private var dartReady = false
  private var dropInstalled = false
  private let copyQueue = DispatchQueue(label: "dev.easymam.import", qos: .userInitiated)

  // Background work.
  private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
  private var continuedTask: BGContinuedProcessingTask?
  private var continuedTaskId: String?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "easymam/platform", binaryMessenger: registrar.messenger())
    shared.channel = channel
    shared.registrar = registrar
    registrar.addMethodCallDelegate(shared, channel: channel)
    NotificationCenter.default.addObserver(
      shared, selector: #selector(thermalChanged), name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
  }

  // MARK: - Channel

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "ready":
      // Dart listens now: deliver files opened while the app was starting.
      mediaExtensions = Set((args["extensions"] as? [String] ?? []).map { $0.lowercased() })
      dartReady = true
      installDropInteraction()
      if !openedBeforeReady.isEmpty {
        let urls = openedBeforeReady
        openedBeforeReady = []
        importOpened(urls)
      }
      result(nil)
    case "pickPhotos":
      pickPhotos(result: result)
    case "pickFiles":
      pickFiles(result: result)
    case "share":
      share(paths: args["paths"] as? [String] ?? [], origin: args["origin"] as? [Double], result: result)
    case "excludeFromBackup":
      var url = URL(fileURLWithPath: args["path"] as? String ?? "")
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try? url.setResourceValues(values)
      result(nil)
    case "freeDiskSpace":
      let url = URL(fileURLWithPath: NSHomeDirectory())
      let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
      result(values?.volumeAvailableCapacityForImportantUsage.map { Int($0) })
    case "deviceInfo":
      result(deviceInfo())
    case "thermalState":
      result(ProcessInfo.processInfo.thermalState.rawValue)
    case "setKeepAwake":
      UIApplication.shared.isIdleTimerDisabled = args["on"] as? Bool ?? false
      result(nil)
    case "beginBackgroundWork":
      beginBackgroundWork()
      result(nil)
    case "endBackgroundWork":
      endBackgroundWork()
      result(nil)
    case "startContinuedTask":
      result(startContinuedTask(title: args["title"] as? String ?? "", subtitle: args["subtitle"] as? String ?? ""))
    case "updateContinuedTask":
      updateContinuedTask(fraction: args["fraction"] as? Double, subtitle: args["subtitle"] as? String)
      result(nil)
    case "finishContinuedTask":
      finishContinuedTask(success: args["success"] as? Bool ?? true)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func send(_ method: String, _ arguments: Any? = nil) {
    DispatchQueue.main.async { self.channel?.invokeMethod(method, arguments: arguments) }
  }

  private var presenter: UIViewController? {
    var vc = registrar?.viewController ?? UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
    while let presented = vc?.presentedViewController { vc = presented }
    return vc
  }

  // MARK: - Import destination

  /// Documents/Imported/<subfolder>/<name>, made unique ("clip (2).mov") so nothing is overwritten.
  private func destination(for name: String, subfolder: String? = nil) throws -> URL {
    let fm = FileManager.default
    var dir = try fm.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent("Imported", isDirectory: true)
    if let sub = subfolder, !sub.isEmpty { dir.appendPathComponent(sub, isDirectory: true) }
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let base = (name as NSString).deletingPathExtension
    let ext = (name as NSString).pathExtension
    var url = dir.appendingPathComponent(name)
    var n = 2
    while fm.fileExists(atPath: url.path) {
      url = dir.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
      n += 1
    }
    return url
  }

  /// Copies a file into the library. Photos the engine cannot read (HEIC, RAW, …) are
  /// converted to high-quality JPEG with their metadata (orientation included).
  private func importFile(at source: URL, name: String? = nil, subfolder: String? = nil) throws -> URL {
    let fileName = name ?? source.lastPathComponent
    let ext = (fileName as NSString).pathExtension.lowercased()
    let type = UTType(filenameExtension: ext)
    if let type, type.conforms(to: .image), !mediaExtensions.contains(ext) {
      let jpegName = ((fileName as NSString).deletingPathExtension as NSString).appendingPathExtension("jpg")!
      let target = try destination(for: jpegName, subfolder: subfolder)
      if convertToJPEG(source, target) { return target }
      throw NSError(domain: "easymam", code: 1, userInfo: [NSLocalizedDescriptionKey: "cannot convert \(fileName)"])
    }
    let target = try destination(for: fileName, subfolder: subfolder)
    try FileManager.default.copyItem(at: source, to: target)
    return target
  }

  private func convertToJPEG(_ source: URL, _ target: URL) -> Bool {
    guard let src = CGImageSourceCreateWithURL(source as CFURL, nil),
      let dst = CGImageDestinationCreateWithURL(target as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
    else { return false }
    var props = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]) ?? [:]
    props[kCGImageDestinationLossyCompressionQuality] = 0.95
    CGImageDestinationAddImageFromSource(dst, src, 0, props as CFDictionary)
    return CGImageDestinationFinalize(dst)
  }

  private func isMedia(_ url: URL) -> Bool {
    let ext = url.pathExtension.lowercased()
    if mediaExtensions.contains(ext) { return true }
    guard let type = UTType(filenameExtension: ext) else { return false }
    return type.conforms(to: .movie) || type.conforms(to: .image)
  }

  /// Media in a folder picked or dropped from the Files app (subfolders included, hidden
  /// files skipped), copied under a folder of the same name.
  private func importFolder(_ folder: URL, progress: (Int, Int) -> Void) -> [String] {
    let fm = FileManager.default
    var files: [URL] = []
    if let walker = fm.enumerator(
      at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
    {
      for case let url as URL in walker where isMedia(url) {
        if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { files.append(url) }
      }
    }
    var out: [String] = []
    for (i, file) in files.enumerated() {
      let relative = file.deletingLastPathComponent().path.replacingOccurrences(of: folder.path, with: "")
      let sub = folder.lastPathComponent + relative
      if let copied = coordinatedCopy(file, subfolder: sub) { out.append(copied.path) }
      progress(i + 1, files.count)
    }
    return out
  }

  /// Reads through a file coordinator, which downloads iCloud-only files first.
  private func coordinatedCopy(_ url: URL, subfolder: String? = nil) -> URL? {
    var copied: URL?
    var error: NSError?
    NSFileCoordinator().coordinate(readingItemAt: url, options: [.withoutChanges], error: &error) { readable in
      copied = try? importFile(at: readable, name: url.lastPathComponent, subfolder: subfolder)
    }
    return copied
  }

  // MARK: - Photos

  private func pickPhotos(result: @escaping FlutterResult) {
    guard pendingPick == nil, let presenter else { return result([]) }
    var config = PHPickerConfiguration()
    config.filter = .any(of: [.images, .videos])
    config.selectionLimit = 0
    config.preferredAssetRepresentationMode = .current  // originals, no transcoding
    config.selection = .ordered
    let picker = PHPickerViewController(configuration: config)
    picker.delegate = self
    pendingPick = result
    presenter.present(picker, animated: true)
  }

  // MARK: - Files app

  private func pickFiles(result: @escaping FlutterResult) {
    guard pendingPick == nil, let presenter else { return result([]) }
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.movie, .image, .folder], asCopy: false)
    picker.allowsMultipleSelection = true
    picker.delegate = self
    pendingPick = result
    presenter.present(picker, animated: true)
  }

  private func importURLs(_ urls: [URL], completion: @escaping ([String]) -> Void) {
    copyQueue.async {
      var out: [String] = []
      let total = urls.count
      for (i, url) in urls.enumerated() {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
          out += self.importFolder(url) { done, count in self.send("importProgress", ["done": done, "total": count]) }
        } else if self.isMedia(url), let copied = self.coordinatedCopy(url) {
          out.append(copied.path)
        }
        self.send("importProgress", ["done": i + 1, "total": total])
      }
      DispatchQueue.main.async { completion(out) }
    }
  }

  // MARK: - Open in / Share to the app

  /// Files opened with the app ("Open in…", AirDrop). Called by the scene delegate.
  func open(_ urls: [URL]) {
    guard dartReady else {
      openedBeforeReady += urls
      return
    }
    importOpened(urls)
  }

  private func importOpened(_ urls: [URL]) {
    importURLs(urls) { paths in
      if !paths.isEmpty { self.send("opened", paths) }
      // Files handed over through the Inbox are copies: drop them once imported.
      for url in urls where url.path.contains("/Documents/Inbox/") { try? FileManager.default.removeItem(at: url) }
    }
  }

  // MARK: - Drag and drop (iPad and iPhone)

  private func installDropInteraction() {
    guard !dropInstalled, let view = registrar?.viewController?.view ?? presenter?.view else { return }
    view.addInteraction(UIDropInteraction(delegate: self))
    dropInstalled = true
  }

  // MARK: - Share

  private func share(paths: [String], origin: [Double]?, result: @escaping FlutterResult) {
    guard let presenter else { return result(nil) }
    let sheet = UIActivityViewController(activityItems: paths.map { URL(fileURLWithPath: $0) }, applicationActivities: nil)
    if let popover = sheet.popoverPresentationController {
      popover.sourceView = presenter.view
      if let o = origin, o.count == 4 {
        popover.sourceRect = CGRect(x: o[0], y: o[1], width: o[2], height: o[3])
      } else {
        popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
        popover.permittedArrowDirections = []
      }
    }
    sheet.completionWithItemsHandler = { _, _, _, _ in result(nil) }
    presenter.present(sheet, animated: true)
  }

  // MARK: - Device

  private func deviceInfo() -> [String: Any] {
    var system = utsname()
    uname(&system)
    let model = withUnsafeBytes(of: &system.machine) { raw in
      String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    }
    return [
      "model": model,
      "name": UIDevice.current.model,
      "system": UIDevice.current.systemVersion,
      "isTablet": UIDevice.current.userInterfaceIdiom == .pad,
      "physicalMemory": Int(ProcessInfo.processInfo.physicalMemory),
      "availableMemory": Int(os_proc_available_memory()),
      "backgroundGpu": BGTaskScheduler.supportedResources.contains(.gpu),
      "simulator": Self.isSimulator,
    ]
  }

  private static var isSimulator: Bool {
    #if targetEnvironment(simulator)
      return true
    #else
      return false
    #endif
  }

  @objc private func thermalChanged() {
    send("thermal", ProcessInfo.processInfo.thermalState.rawValue)
  }

  // MARK: - Background work

  /// A few more seconds after leaving the foreground, so the running step reaches a safe point.
  private func beginBackgroundWork() {
    guard backgroundTask == .invalid else { return }
    backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Easy MAM AI analysis") { [weak self] in
      self?.send("backgroundExpired")
      self?.endBackgroundWork()
    }
  }

  private func endBackgroundWork() {
    guard backgroundTask != .invalid else { return }
    UIApplication.shared.endBackgroundTask(backgroundTask)
    backgroundTask = .invalid
  }

  /// Analysis the user started keeps running after they leave the app, as a system task with
  /// progress (Live Activity). GPU work in the background needs the device to support it and
  /// the continued-processing GPU entitlement; returns {"submitted", "gpu"}.
  private func startContinuedTask(title: String, subtitle: String) -> [String: Any] {
    if continuedTask != nil || continuedTaskId != nil { return ["submitted": true, "gpu": false] }
    let bundle = Bundle.main.bundleIdentifier ?? "dev.easymam.easyMam"
    let identifier = "\(bundle).analysis.\(UUID().uuidString.prefix(8))"
    let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { [weak self] task in
      guard let self, let task = task as? BGContinuedProcessingTask else { return }
      DispatchQueue.main.async {
        self.continuedTask = task
        task.progress.totalUnitCount = 1000
        task.expirationHandler = { [weak self] in
          self?.send("continuedTaskExpired")
          self?.continuedTask = nil
          self?.continuedTaskId = nil
        }
        self.send("continuedTaskStarted")
      }
    }
    guard registered else { return ["submitted": false, "gpu": false] }
    func submit(gpu: Bool) -> Bool {
      let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: title, subtitle: subtitle)
      request.strategy = .queue
      if gpu { request.requiredResources = .gpu }
      do {
        try BGTaskScheduler.shared.submit(request)
        return true
      } catch {
        return false
      }
    }
    let gpuCapable = BGTaskScheduler.supportedResources.contains(.gpu)
    if gpuCapable && submit(gpu: true) {
      continuedTaskId = identifier
      return ["submitted": true, "gpu": true]
    }
    if submit(gpu: false) {
      continuedTaskId = identifier
      return ["submitted": true, "gpu": false]
    }
    return ["submitted": false, "gpu": false]
  }

  private func updateContinuedTask(fraction: Double?, subtitle: String?) {
    guard let task = continuedTask else { return }
    if let f = fraction { task.progress.completedUnitCount = Int64(max(0, min(1, f)) * 1000) }
    if let s = subtitle { task.updateTitle(task.title, subtitle: s) }
  }

  private func finishContinuedTask(success: Bool) {
    if let task = continuedTask {
      task.progress.completedUnitCount = task.progress.totalUnitCount
      task.setTaskCompleted(success: success)
    } else if let id = continuedTaskId {
      BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: id)
    }
    continuedTask = nil
    continuedTaskId = nil
  }
}

// MARK: - Item providers

extension PlatformServices {
  /// The concrete type to load an item as: its original movie format (MPEG-4, QuickTime…),
  /// else its original image format (HEIC, JPEG, RAW…). Abstract types such as public.movie
  /// have no file representation of their own.
  static func originalType(of provider: NSItemProvider) -> UTType? {
    let types = provider.registeredContentTypes
    return types.first { $0.conforms(to: .movie) || ($0.conforms(to: .audiovisualContent) && !$0.conforms(to: .audio)) }
      ?? types.first { $0.conforms(to: .image) }
  }
}

// MARK: - PHPicker

extension PlatformServices: PHPickerViewControllerDelegate {
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let result = pendingPick else { return }
    pendingPick = nil
    if results.isEmpty { return result([]) }
    var paths = [String?](repeating: nil, count: results.count)
    let group = DispatchGroup()
    var done = 0
    let lock = NSLock()
    for (i, item) in results.enumerated() {
      let provider = item.itemProvider
      guard let type = Self.originalType(of: provider) else { continue }
      group.enter()
      provider.loadFileRepresentation(for: type, openInPlace: false) { url, _, _ in
        // The temporary file only exists during this callback: copy it now.
        let name = provider.suggestedName.map { name in
          (name as NSString).pathExtension.isEmpty ? "\(name).\(url?.pathExtension ?? "")" : name
        }
        let copied = url.flatMap { try? self.importFile(at: $0, name: name ?? $0.lastPathComponent) }
        lock.lock()
        paths[i] = copied?.path
        done += 1
        let count = done
        lock.unlock()
        self.send("importProgress", ["done": count, "total": results.count])
        group.leave()
      }
    }
    group.notify(queue: .main) { result(paths.compactMap { $0 }) }
  }
}

// MARK: - Document picker

extension PlatformServices: UIDocumentPickerDelegate {
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = pendingPick else { return }
    pendingPick = nil
    importURLs(urls) { result($0) }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pendingPick?([])
    pendingPick = nil
  }
}

// MARK: - Drop

extension PlatformServices: UIDropInteractionDelegate {
  private static let dropTypes = [UTType.movie, UTType.image, UTType.folder]

  func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
    session.hasItemsConforming(toTypeIdentifiers: Self.dropTypes.map(\.identifier))
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
    UIDropProposal(operation: .copy)
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: UIDropSession) {
    send("dropEnter")
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: UIDropSession) {
    send("dropExit")
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: UIDropSession) {
    send("dropExit")
  }

  func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
    send("dropExit")
    var paths: [String] = []
    let lock = NSLock()
    let group = DispatchGroup()
    for item in session.items {
      let provider = item.itemProvider
      if provider.hasItemConformingToTypeIdentifier(UTType.folder.identifier) {
        group.enter()
        provider.loadInPlaceFileRepresentation(forTypeIdentifier: UTType.folder.identifier) { url, _, _ in
          guard let url else { return group.leave() }
          self.copyQueue.async {
            let scoped = url.startAccessingSecurityScopedResource()
            let found = self.importFolder(url) { done, total in
              self.send("importProgress", ["done": done, "total": total])
            }
            if scoped { url.stopAccessingSecurityScopedResource() }
            lock.lock()
            paths += found
            lock.unlock()
            group.leave()
          }
        }
        continue
      }
      guard let type = Self.originalType(of: provider) else { continue }
      group.enter()
      provider.loadFileRepresentation(for: type, openInPlace: false) { url, _, _ in
        if let url, let copied = try? self.importFile(at: url, name: provider.suggestedName.map {
          ($0 as NSString).pathExtension.isEmpty ? "\($0).\(url.pathExtension)" : $0
        } ?? url.lastPathComponent) {
          lock.lock()
          paths.append(copied.path)
          lock.unlock()
        }
        group.leave()
      }
    }
    group.notify(queue: .main) {
      if !paths.isEmpty { self.send("dropped", paths) }
    }
  }
}
