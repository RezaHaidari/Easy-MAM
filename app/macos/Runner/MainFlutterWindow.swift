import Cocoa
import ImageIO
import FlutterMacOS
import UniformTypeIdentifiers

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerMediaPicker(flutterViewController)
    // Closing the window while folders are watched keeps the app (and its engine) running.
    self.isReleasedWhenClosed = false

    super.awakeFromNib()
  }

  /// The platform channel on macOS: one open panel for videos, images and folders
  /// together (file_selector offers files or a folder, not both), a folder panel for
  /// watched folders, and photo conversion (HEIC, RAW) for the engine.
  private func registerMediaPicker(_ controller: FlutterViewController) {
    let channel = FlutterMethodChannel(name: "easymam/platform", binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      let args = call.arguments as? [String: Any] ?? [:]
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
        self?.present(panel) { result($0 == .OK ? panel.urls.map { $0.path } : []) }
      case "pickFolder":
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true
        self?.present(panel) { result($0 == .OK ? panel.url?.path : nil) }
      case "setBusy":
        (NSApp.delegate as? AppDelegate)?.busy = args["on"] as? Bool ?? false
        result(nil)
      case "keepRunning":
        (NSApp.delegate as? AppDelegate)?.keepRunning = args["on"] as? Bool ?? false
        result(nil)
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

  private func present(_ panel: NSOpenPanel, _ finish: @escaping (NSApplication.ModalResponse) -> Void) {
    panel.beginSheetModal(for: self, completionHandler: finish)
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
