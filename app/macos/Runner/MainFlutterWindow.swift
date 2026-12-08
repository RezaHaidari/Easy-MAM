import Cocoa
import ImageIO
import FlutterMacOS
import Quartz
import UniformTypeIdentifiers

class MainFlutterWindow: NSWindow {
  /// Where the window's size and place are kept between launches. Renamed when the default
  /// size grows, so windows saved at the old default open at the new one once.
  private static let frameName = "EasyMAMMainWindow2"
  /// The smallest the window gets: the app's layout needs at least 1024 pt.
  private static let minimumSize = NSSize(width: 1024, height: 640)

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // Centre the initial window in the usable area. Later launches restore the saved frame.
    let screen = (self.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1600, height: 1035)
    let size = NSSize(
      width: max(Self.minimumSize.width, min(1346, screen.width * 0.9)),
      height: max(Self.minimumSize.height, min(768, screen.height)))
    self.setFrame(
      NSRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2, width: size.width, height: size.height),
      display: true)
    FileHandle.standardError.write("DBGFRAME screen=\(screen) size=\(size) after setFrame=\(self.frame)\n".data(using: .utf8)!)
    self.setFrameUsingName(Self.frameName)
    FileHandle.standardError.write("DBGFRAME after using=\(self.frame)\n".data(using: .utf8)!)
    self.setFrameAutosaveName(Self.frameName)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerMediaPicker(flutterViewController)
    (NSApp.delegate as? AppDelegate)?.attachTray(to: self, controller: flutterViewController)
    // Closing the window while folders are watched keeps the app (and its engine) running.
    self.isReleasedWhenClosed = false

    // A unified window: the app draws its own sidebar and toolbar under the traffic lights.
    self.styleMask.insert(.fullSizeContentView)
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.toolbarStyle = .unified
    // The layout is designed for 1024 pt and wider (the web app's desktop breakpoint).
    self.minSize = Self.minimumSize
    if self.frame.width < Self.minimumSize.width || self.frame.height < Self.minimumSize.height {
      var frame = self.frame
      frame.size = NSSize(
        width: max(Self.minimumSize.width, frame.width, size.width),
        height: max(Self.minimumSize.height, frame.height))
      self.setFrame(frame, display: true)
    }

    super.awakeFromNib()
    FileHandle.standardError.write("DBGFRAME end=\(self.frame)\n".data(using: .utf8)!)
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { FileHandle.standardError.write("DBGFRAME 3s=\(self.frame)\n".data(using: .utf8)!) }
  }

  /// The platform channel on macOS: one open panel for videos, images and folders
  /// together (file_selector offers files or a folder, not both), a folder panel for
  /// watched folders, and photo conversion (HEIC, RAW) for the engine.
  private func registerMediaPicker(_ controller: FlutterViewController) {
    let channel = FlutterMethodChannel(name: "easymam/platform", binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self, weak controller] call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      let host = controller?.view.window ?? self
      switch call.method {
      case "pickMedia":
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.resolvesAliases = true
        if let title = args["title"] as? String { panel.message = title }
        if let button = args["button"] as? String { panel.prompt = button }
        let types = (args["extensions"] as? [String] ?? []).compactMap { UTType(filenameExtension: $0) }
        if !types.isEmpty { panel.allowedContentTypes = types }
        guard let host else { return result([]) }
        panel.beginSheetModal(for: host) { result($0 == .OK ? panel.urls.map { $0.path } : []) }
      case "pickFolder":
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true
        guard let host else { return result(nil) }
        panel.beginSheetModal(for: host) { result($0 == .OK ? panel.url?.path : nil) }
      case "shareText":
        // The share menu (Mail, Messages, AirDrop, Notes …) under the pointer.
        guard let view = host?.contentView else { return result(nil) }
        let text = args["text"] as? String ?? ""
        let item: Any = URL(string: text).flatMap { $0.scheme == nil ? nil : $0 } ?? text
        var point = view.convert(host?.mouseLocationOutsideOfEventStream ?? .zero, from: nil)
        if let o = args["origin"] as? [Double], o.count == 4 {
          point = NSPoint(x: o[0] + o[2] / 2, y: view.bounds.height - (o[1] + o[3]))
        }
        NSSharingServicePicker(items: [item])
          .show(relativeTo: NSRect(origin: point, size: NSSize(width: 1, height: 1)), of: view, preferredEdge: .minY)
        result(nil)
      case "startWindowDrag":
        // The app's toolbar moves the window (the title bar is drawn by Flutter).
        if let window = self, let event = NSApp.currentEvent { window.performDrag(with: event) }
        result(nil)
      case "zoomWindow":
        // Double-clicking the toolbar does what the user chose in System Settings.
        let action = UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") ?? "Maximize"
        if action == "Minimize" { self?.miniaturize(nil) } else if action != "None" { self?.zoom(nil) }
        result(nil)
      case "isFullScreen":
        result(host?.styleMask.contains(.fullScreen) ?? false)
      case "toggleFullScreen":
        // The player's full screen (F): the window fills the screen too.
        if host === self { self?.toggleFullScreen(nil) }
        result(nil)
      case "copyImage":
        // "Copy frame as image" in the player's menu.
        guard let data = (args["png"] as? FlutterStandardTypedData)?.data, let image = NSImage(data: data) else {
          return result(false)
        }
        NSPasteboard.general.clearContents()
        result(NSPasteboard.general.writeObjects([image]))
      case "setBusy":
        (NSApp.delegate as? AppDelegate)?.busy = args["on"] as? Bool ?? false
        result(nil)
      case "keepRunning":
        (NSApp.delegate as? AppDelegate)?.keepRunning = args["on"] as? Bool ?? false
        result(nil)
      case "quickLook":
        // Cloud documents (Word, Excel, PowerPoint, PDF …) in the Quick Look panel.
        let urls = (args["paths"] as? [String] ?? []).map { URL(fileURLWithPath: $0) as NSURL }
        guard !urls.isEmpty, let window = host else { return result(false) }
        QuickLookItems.shared.show(urls, at: args["index"] as? Int ?? 0, from: window)
        result(true)
      case "convertImage":
        let source = URL(fileURLWithPath: args["source"] as? String ?? "")
        let target = URL(fileURLWithPath: args["target"] as? String ?? "")
        DispatchQueue.global(qos: .userInitiated).async {
          let ok = Self.convertToJPEG(source, target)
          DispatchQueue.main.async { result(ok) }
        }
      default:
        if !CloudAuth.shared.handle(call.method, args, result) { result(FlutterMethodNotImplemented) }
      }
    }
  }

  // The Quick Look panel asks the responder chain who controls it: this window, while it
  // shows files from the app.
  override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { !QuickLookItems.shared.urls.isEmpty }

  override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
    panel.dataSource = QuickLookItems.shared
    panel.delegate = QuickLookItems.shared
    panel.reloadData()
    panel.currentPreviewItemIndex = QuickLookItems.shared.index
  }

  override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
    panel.dataSource = nil
    panel.delegate = nil
  }

  /// Photos the engine does not decode (HEIC, RAW …) as high-quality JPEG, metadata
  /// (orientation included) kept.
  private static func convertToJPEG(_ source: URL, _ target: URL) -> Bool {
    guard let src = CGImageSourceCreateWithURL(source as CFURL, nil),
      let dst = CGImageDestinationCreateWithURL(target as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
    else { return false }
    var props = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]) ?? [:]
    props[kCGImageDestinationLossyCompressionQuality] = 0.95
    CGImageDestinationAddImageFromSource(dst, src, 0, props as CFDictionary)
    return CGImageDestinationFinalize(dst)
  }
}

/// The files the Quick Look panel shows for the app.
final class QuickLookItems: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
  static let shared = QuickLookItems()

  private(set) var urls: [NSURL] = []
  private(set) var index = 0

  func show(_ urls: [NSURL], at index: Int, from window: NSWindow) {
    self.urls = urls
    self.index = max(0, min(index, urls.count - 1))
    guard let panel = QLPreviewPanel.shared() else { return }
    window.makeFirstResponder(window.contentView)
    if panel.isVisible {
      panel.updateController()
      panel.reloadData()
      panel.currentPreviewItemIndex = self.index
    } else {
      panel.updateController()
      panel.makeKeyAndOrderFront(nil)
    }
  }

  func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { urls.count }

  func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { urls[index] }
}
