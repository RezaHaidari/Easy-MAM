import Cocoa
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

    super.awakeFromNib()
  }

  /// One open panel for videos, images and folders together (file_selector offers
  /// files or a folder, not both). Returns the chosen paths, or [] when cancelled.
  private func registerMediaPicker(_ controller: FlutterViewController) {
    let channel = FlutterMethodChannel(name: "easymam/platform", binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "pickMedia" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      let panel = NSOpenPanel()
      panel.canChooseFiles = true
      panel.canChooseDirectories = true
      panel.allowsMultipleSelection = true
      panel.resolvesAliases = true
      if let title = args["title"] as? String { panel.message = title }
      if let button = args["button"] as? String { panel.prompt = button }
      let types = (args["extensions"] as? [String] ?? []).compactMap { UTType(filenameExtension: $0) }
      if !types.isEmpty { panel.allowedContentTypes = types }
      let finish: (NSApplication.ModalResponse) -> Void = { response in
        result(response == .OK ? panel.urls.map { $0.path } : [])
      }
      if let window = self { panel.beginSheetModal(for: window, completionHandler: finish) } else { finish(panel.runModal()) }
    }
  }
}
