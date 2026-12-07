import Cocoa
import FlutterMacOS
import Quartz

@main
class AppDelegate: FlutterAppDelegate {
  /// While folders or the whole Mac are watched, closing the window keeps the app running
  /// in the menu bar, so new files keep being found and analysed.
  var keepRunning = false { didSet { updateActivity() } }

  /// Analysis is running or queued.
  var busy = false {
    didSet { updateActivity() }
  }
  private(set) var statusItem: NSStatusItem?
  private lazy var statusIcon: NSImage? = {
    let key = FlutterDartProject.lookupKey(forAsset: "assets/brand/logo.png")
    let icon = NSImage(contentsOf: Bundle.main.bundleURL.appendingPathComponent(key))
    icon?.size = NSSize(width: 19, height: 19)
    icon?.isTemplate = true
    icon?.accessibilityDescription = "Easy MAM AI"
    return icon
  }()
  private var activity: NSObjectProtocol?
  private var panel: TrayPanel?
  private var compactChannel: FlutterMethodChannel?
  private var desktopFrame = NSRect.zero

  func attachTray(to window: MainFlutterWindow, controller: FlutterViewController) {
    let channel = FlutterMethodChannel(name: "easymam/compact", binaryMessenger: controller.engine.binaryMessenger)
    compactChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "isCompact": result(self.panel?.contentViewController != nil)
      case "restore": result(nil); self.openWindow()
      case "dismiss": result(nil); self.hidePanel()
      case "quit": result(nil); self.quit()
      default: result(FlutterMethodNotImplemented)
      }
    }
    let center = NotificationCenter.default
    center.addObserver(self, selector: #selector(showStatusItem), name: NSWindow.didMiniaturizeNotification, object: window)
    center.addObserver(self, selector: #selector(restoreDesktopView), name: NSWindow.didDeminiaturizeNotification, object: window)
    center.addObserver(self, selector: #selector(mainClosing), name: NSWindow.willCloseNotification, object: window)
    center.addObserver(self, selector: #selector(appDeactivated), name: NSApplication.didResignActiveNotification, object: NSApp)
    center.addObserver(self, selector: #selector(positionVisiblePanel), name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
  }

  /// Without this, macOS App Nap slows a window-less or background app to a crawl: timers
  /// fire minutes late and file events pile up, so new files would wait until the window
  /// is in front again. Idle system sleep is still allowed.
  private func updateActivity() {
    if keepRunning || busy {
      guard activity == nil else { return }
      activity = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiatedAllowingIdleSystemSleep, .suddenTerminationDisabled],
        reason: busy ? "Analysing photos and videos" : "Watching folders for new photos and videos")
    } else if let a = activity {
      ProcessInfo.processInfo.endActivity(a)
      activity = nil
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    if keepRunning || mainFlutterWindow?.isMiniaturized == true || panel?.contentViewController != nil {
      showStatusItem()
      return false
    }
    return true
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag || statusItem != nil { openWindow() }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  @objc private func showStatusItem() {
    guard statusItem == nil else { return }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = statusIcon
    item.button?.toolTip = "Easy MAM AI"
    item.button?.target = self
    item.button?.action = #selector(statusClick(_:))
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    statusItem = item
  }

  @objc private func mainClosing() {
    if keepRunning { showStatusItem() }
  }

  private func removeStatusItem() {
    if let item = statusItem { NSStatusBar.system.removeStatusItem(item) }
    statusItem = nil
  }

  @objc private func statusClick(_ sender: NSStatusBarButton) {
    if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
      let menu = NSMenu()
      menu.addItem(withTitle: "Open main window", action: #selector(openWindow), keyEquivalent: "").target = self
      menu.addItem(withTitle: "Quit Easy MAM AI", action: #selector(quit), keyEquivalent: "").target = self
      menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.minY), in: sender)
    } else if panel?.isVisible == true {
      hidePanel()
    } else {
      showPanel()
    }
  }

  private func showPanel() {
    guard let window = mainFlutterWindow, let button = statusItem?.button else { return }
    let panel = self.panel ?? TrayPanel()
    self.panel = panel
    if panel.contentViewController == nil {
      guard let controller = window.contentViewController else { return }
      desktopFrame = window.frame
      window.contentViewController = nil
      panel.contentViewController = controller
      compactChannel?.invokeMethod("modeChanged", arguments: true)
    }
    panel.position(under: button)
    NSApp.activate(ignoringOtherApps: true)
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(panel.contentViewController?.view)
  }

  @objc private func positionVisiblePanel() {
    if let panel, panel.isVisible, let button = statusItem?.button { panel.position(under: button) }
  }

  @objc private func appDeactivated() {
    if NSApp.modalWindow == nil && panel?.attachedSheet == nil { hidePanel() }
  }

  private func hidePanel() {
    guard let panel, panel.attachedSheet == nil else { return }
    panel.orderOut(nil)
  }

  @objc private func restoreDesktopView() {
    if let panel, let controller = panel.contentViewController, let window = mainFlutterWindow {
      if let sheet = panel.attachedSheet {
        if !window.isMiniaturized { window.miniaturize(nil) }
        sheet.makeKeyAndOrderFront(nil)
        return
      }
      panel.orderOut(nil)
      panel.contentViewController = nil
      controller.view.setFrameSize(window.contentRect(forFrameRect: desktopFrame).size)
      window.contentViewController = controller
      window.setFrame(window.constrainFrameRect(desktopFrame, to: window.screen), display: true)
      window.makeFirstResponder(controller.view)
      self.panel = nil
      compactChannel?.invokeMethod("modeChanged", arguments: false)
    }
    removeStatusItem()
  }

  @objc private func openWindow() {
    if let sheet = panel?.attachedSheet { sheet.makeKeyAndOrderFront(nil); return }
    restoreDesktopView()
    NSApp.activate(ignoringOtherApps: true)
    if mainFlutterWindow?.isMiniaturized == true { mainFlutterWindow?.deminiaturize(nil) }
    mainFlutterWindow?.makeKeyAndOrderFront(nil)
  }

  @objc private func quit() {
    keepRunning = false
    NSApp.terminate(nil)
  }
}

private final class TrayPanel: NSPanel {
  init() {
    super.init(contentRect: .zero, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    title = "Easy MAM AI"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isMovable = false
    isReleasedWhenClosed = false
    isFloatingPanel = true
    hidesOnDeactivate = false
    collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
    for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
      standardWindowButton(button)?.isHidden = true
    }
  }

  override var canBecomeKey: Bool { true }

  func position(under button: NSStatusBarButton) {
    guard let anchor = button.window, let screen = anchor.screen ?? NSScreen.main else { return }
    let icon = anchor.convertToScreen(button.convert(button.bounds, to: nil))
    let work = screen.visibleFrame.insetBy(dx: 4, dy: 4)
    let width = min(452, work.width), height = min(600, work.height)
    let x = min(max(icon.midX - width / 2, work.minX), work.maxX - width)
    let top = min(icon.minY, work.maxY)
    setFrame(NSRect(x: x, y: max(work.minY, top - height), width: width, height: height), display: true)
  }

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
}
