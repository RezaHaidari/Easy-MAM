import BackgroundTasks
import Flutter
import ImageIO
import Network
import PhotosUI
import QuickLook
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
  private var openedBeforeReady: [(URL, Bool)] = []
  private var pendingFolderPick = false
  private var dartReady = false
  private var dropInstalled = false
  private var quickLook: QuickLookSource?  // the preview's files, kept while it shows
  private let copyQueue = DispatchQueue(label: "dev.easymam.import", qos: .userInitiated)

  // Background work.
  private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
  private var continuedTask: BGContinuedProcessingTask?
  private var continuedTaskId: String?

  // Background tasks: events wait until Dart says it listens.
  private var dartListening = false
  private var pendingEvents: [(String, Any?)] = []

  // Wi-Fi or mobile data (model downloads wait for Wi-Fi unless allowed).
  private let pathMonitor = NWPathMonitor()
  private var currentPath: NWPath?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "easymam/platform", binaryMessenger: registrar.messenger())
    shared.channel = channel
    shared.dartListening = false  // a new engine: its Dart says when it listens
    shared.registrar = registrar
    registrar.addMethodCallDelegate(shared, channel: channel)
    NotificationCenter.default.addObserver(
      shared, selector: #selector(thermalChanged), name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
    shared.pathMonitor.pathUpdateHandler = { path in
      DispatchQueue.main.async { shared.currentPath = path }
    }
    shared.pathMonitor.start(queue: DispatchQueue(label: "dev.easymam.network"))
  }

  /// "wifi" (also wired), "cellular", "none" or "unknown".
  private var networkKind: String {
    guard let path = currentPath ?? Optional(pathMonitor.currentPath) else { return "unknown" }
    if path.status != .satisfied { return "none" }
    if path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet) { return "wifi" }
    if path.usesInterfaceType(.cellular) || path.isExpensive { return "cellular" }
    return "unknown"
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
    case "pickFolder":
      pickFolder(result: result)
    case "restoreAccess":
      copyQueue.async {
        let moved = FileAccess.shared.restore()
        DispatchQueue.main.async { result(moved) }
      }
    case "forgetAccess":
      FileAccess.shared.forget(args["path"] as? String ?? "")
      result(nil)
    case "ensureLocal":
      // iCloud Drive files may be in the cloud only: a coordinated read downloads them.
      let path = args["path"] as? String ?? ""
      copyQueue.async {
        var ok = false
        coordinatedRead(URL(fileURLWithPath: path)) { ok = FileManager.default.isReadableFile(atPath: $0.path) }
        DispatchQueue.main.async { result(ok) }
      }
    case "convertImage":
      let source = URL(fileURLWithPath: args["source"] as? String ?? "")
      let target = URL(fileURLWithPath: args["target"] as? String ?? "")
      copyQueue.async {
        var ok = false
        coordinatedRead(source) { ok = convertToJPEG($0, target) }
        DispatchQueue.main.async { result(ok) }
      }
    case "photosAccess":
      PhotosLibrary.shared.access(request: args["request"] as? Bool ?? false) { result($0) }
    case "watchPhotos":
      PhotosLibrary.shared.onChange = { [weak self] in self?.send("photosChanged") }
      PhotosLibrary.shared.setWatching(args["on"] as? Bool ?? false)
      result(nil)
    case "photoChanges":
      let token = args["token"] as? String
      copyQueue.async {
        let changes = PhotosLibrary.shared.changes(since: token)
        DispatchQueue.main.async { result(changes) }
      }
    case "photoAssets":
      let ids = args["ids"] as? [String] ?? []
      copyQueue.async {
        let assets = PhotosLibrary.shared.assets(ids)
        DispatchQueue.main.async { result(assets) }
      }
    case "photoAlbums":
      copyQueue.async {
        let albums = PhotosLibrary.shared.albums()
        DispatchQueue.main.async { result(albums) }
      }
    case "photoThumbnail":
      PhotosLibrary.shared.thumbnail(
        args["id"] as? String ?? "", to: URL(fileURLWithPath: args["output"] as? String ?? ""),
        maxSide: args["maxSide"] as? Int ?? 480
      ) { ok in DispatchQueue.main.async { result(ok) } }
    case "materializePhoto":
      let id = args["id"] as? String ?? ""
      PhotosLibrary.shared.materialize(
        id, into: URL(fileURLWithPath: args["directory"] as? String ?? NSTemporaryDirectory()),
        baseName: args["name"] as? String ?? "asset",
        progress: { [weak self] p in self?.send("materializeProgress", ["id": id, "fraction": p]) }
      ) { path in DispatchQueue.main.async { result(path) } }
    case "share":
      share(paths: args["paths"] as? [String] ?? [], origin: args["origin"] as? [Double], result: result)
    case "shareText":
      let text = args["text"] as? String ?? ""
      let item: Any = URL(string: text).flatMap { $0.scheme == nil ? nil : $0 } ?? text
      present(sheet: UIActivityViewController(activityItems: [item], applicationActivities: nil),
              origin: args["origin"] as? [Double], result: result)
    case "copyImage":
      // "Copy frame as image" in the player's menu.
      guard let data = (args["png"] as? FlutterStandardTypedData)?.data, let image = UIImage(data: data) else {
        return result(false)
      }
      UIPasteboard.general.image = image
      result(true)
    case "quickLook":
      // Cloud documents (Word, Excel, PowerPoint, PDF …) in the system's preview.
      let urls = (args["paths"] as? [String] ?? []).map { URL(fileURLWithPath: $0) }
      guard !urls.isEmpty, let presenter else { return result(false) }
      let preview = QLPreviewController()
      quickLook = QuickLookSource(urls)
      preview.dataSource = quickLook
      preview.currentPreviewItemIndex = max(0, min(args["index"] as? Int ?? 0, urls.count - 1))
      presenter.present(preview, animated: true)
      result(true)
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
    case "networkKind":
      result(networkKind)
    case "backgroundReady":
      dartListening = true
      let events = pendingEvents
      pendingEvents = []
      for (method, arguments) in events { send(method, arguments) }
      result(nil)
    case "scheduleBackgroundTasks":
      BackgroundTasks.shared.schedule(
        refresh: args["refresh"] as? Bool ?? false, process: args["process"] as? Bool ?? false)
      result(nil)
    case "finishBackgroundTask":
      BackgroundTasks.shared.finish(args["kind"] as? String ?? "", success: args["success"] as? Bool ?? true)
      result(nil)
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
      if !CloudAuth.shared.handle(call.method, args, result) { result(FlutterMethodNotImplemented) }
    }
  }

  /// A Dart engine is attached (the app's, or a background one).
  var hasDart: Bool { channel != nil }

  /// Background task events, held until Dart listens.
  func sendBackgroundEvent(_ method: String, _ arguments: Any?) {
    if dartListening { send(method, arguments) } else { pendingEvents.append((method, arguments)) }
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

  /// Documents/Received/<subfolder>/<name> (files that arrive only as a copy: AirDrop,
  /// other apps, Photos without access), made unique ("clip (2).mov") so nothing is
  /// overwritten. The folder shows in the Files app.
  private func destination(for name: String, subfolder: String? = nil) throws -> URL {
    let fm = FileManager.default
    var dir = try fm.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent("Received", isDirectory: true)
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

  private func isMedia(_ url: URL) -> Bool {
    let ext = url.pathExtension.lowercased()
    if mediaExtensions.contains(ext) { return true }
    guard let type = UTType(filenameExtension: ext) else { return false }
    return type.conforms(to: .movie) || type.conforms(to: .image)
  }

  /// A copy in Documents/Received (read through a file coordinator, which downloads
  /// iCloud-only files first).
  private func coordinatedCopy(_ url: URL, subfolder: String? = nil) -> URL? {
    var copied: URL?
    coordinatedRead(url) { readable in
      copied = try? importFile(at: readable, name: url.lastPathComponent, subfolder: subfolder)
    }
    return copied
  }

  // MARK: - Photos

  /// Returns {"assets": [asset], "files": [path]}: items read from the Photos library where
  /// they are (with access to it), else copies in Documents/Received.
  private func pickPhotos(result: @escaping FlutterResult) {
    guard pendingPick == nil, let presenter else { return result(["assets": [], "files": []]) }
    var config = PHPickerConfiguration(photoLibrary: .shared())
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

  /// Files and folders, used where they are (the app keeps access to them). Returns paths.
  private func pickFiles(result: @escaping FlutterResult) {
    guard pendingPick == nil, let presenter else { return result([]) }
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.movie, .image, .folder], asCopy: false)
    picker.allowsMultipleSelection = true
    picker.delegate = self
    pendingPick = result
    pendingFolderPick = false
    presenter.present(picker, animated: true)
  }

  /// One folder to watch; returns its path or nil.
  private func pickFolder(result: @escaping FlutterResult) {
    guard pendingPick == nil, let presenter else { return result(nil) }
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
    picker.allowsMultipleSelection = false
    picker.delegate = self
    pendingPick = result
    pendingFolderPick = true
    presenter.present(picker, animated: true)
  }

  /// Keeps access to picked or opened [urls] and returns their paths.
  private func useInPlace(_ urls: [URL]) -> [String] {
    urls.filter { FileAccess.shared.remember($0) }.map(\.path)
  }

  /// Copies of files that cannot be used in place (Documents/Received); returns paths.
  private func receiveCopies(_ urls: [URL], completion: @escaping ([String]) -> Void) {
    copyQueue.async {
      var out: [String] = []
      for (i, url) in urls.enumerated() {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if self.isMedia(url), let copied = self.coordinatedCopy(url) { out.append(copied.path) }
        self.send("importProgress", ["done": i + 1, "total": urls.count])
      }
      DispatchQueue.main.async { completion(out) }
    }
  }

  // MARK: - Open in / Share to the app

  /// Files opened with the app ("Open in…", AirDrop) and whether they are opened in place
  /// (from the Files app). Called by the scene delegate.
  func open(_ items: [(URL, Bool)]) {
    guard dartReady else {
      openedBeforeReady += items
      return
    }
    importOpened(items)
  }

  private func importOpened(_ items: [(URL, Bool)]) {
    let inPlace = useInPlace(items.filter(\.1).map(\.0))
    let copies = items.filter { !$0.1 }.map(\.0)
    receiveCopies(copies) { received in
      let paths = inPlace + received
      if !paths.isEmpty { self.send("opened", paths) }
      // Files handed over through the Inbox are copies: drop them once received.
      for url in copies where url.path.contains("/Documents/Inbox/") { try? FileManager.default.removeItem(at: url) }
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
    present(sheet: UIActivityViewController(activityItems: paths.map { URL(fileURLWithPath: $0) }, applicationActivities: nil),
            origin: origin, result: result)
  }

  /// The share sheet, anchored at [origin] on iPads.
  private func present(sheet: UIActivityViewController, origin: [Double]?, result: @escaping FlutterResult) {
    guard let presenter else { return result(nil) }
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
    if results.isEmpty { return result(["assets": [], "files": []]) }
    // With access to the library, picked items are used where they are.
    PhotosLibrary.shared.access(request: true) { _ in
      let ids = results.compactMap(\.assetIdentifier)
      let assets = PhotosLibrary.shared.assets(ids)
      let found = Set(assets.compactMap { $0["id"] as? String })
      let rest = results.filter { $0.assetIdentifier.map { !found.contains($0) } ?? true }
      self.copyPicked(rest) { files in result(["assets": assets, "files": files]) }
    }
  }

  /// Copies of picked items the app cannot read from the library (Documents/Received).
  private func copyPicked(_ results: [PHPickerResult], completion: @escaping ([String]) -> Void) {
    if results.isEmpty { return completion([]) }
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
    group.notify(queue: .main) { completion(paths.compactMap { $0 }) }
  }
}

// MARK: - Document picker

extension PlatformServices: UIDocumentPickerDelegate {
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = pendingPick else { return }
    pendingPick = nil
    let paths = useInPlace(urls)
    result(pendingFolderPick ? paths.first as Any : paths)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pendingPick?(pendingFolderPick ? nil : [])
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
          if let url, FileAccess.shared.remember(url) {
            lock.lock()
            paths.append(url.path)
            lock.unlock()
          }
          group.leave()
        }
        continue
      }
      guard let type = Self.originalType(of: provider) else { continue }
      group.enter()
      // From the Files app the file is used where it is; anything else arrives as a copy.
      provider.loadInPlaceFileRepresentation(forTypeIdentifier: type.identifier) { url, inPlace, _ in
        if let url, inPlace, FileAccess.shared.remember(url) {
          lock.lock()
          paths.append(url.path)
          lock.unlock()
          return group.leave()
        }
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
    }
    group.notify(queue: .main) {
      if !paths.isEmpty { self.send("dropped", paths) }
    }
  }
}

/// The files a QLPreviewController shows (it keeps only a weak reference to its source).
final class QuickLookSource: NSObject, QLPreviewControllerDataSource {
  let urls: [URL]
  init(_ urls: [URL]) { self.urls = urls }

  func numberOfPreviewItems(in controller: QLPreviewController) -> Int { urls.count }

  func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
    urls[index] as NSURL
  }
}
