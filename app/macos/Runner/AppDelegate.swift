import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  /// While folders or the whole Mac are watched, closing the window keeps the app running
  /// in the menu bar, so new files keep being found and analysed.
  var keepRunning = false {
    didSet {
      if !keepRunning { removeStatusItem() }
      updateActivity()
    }
  }

  /// Analysis is running or queued.
  var busy = false {
    didSet { updateActivity() }
  }
  private var statusItem: NSStatusItem?
  private var activity: NSObjectProtocol?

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
    if keepRunning {
      showStatusItem()
      return false
    }
    return true
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag { openWindow() }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  private func showStatusItem() {
    guard statusItem == nil else { return }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "sparkle.magnifyingglass", accessibilityDescription: "Easy MAM AI")
    let menu = NSMenu()
    menu.addItem(withTitle: "Open Easy MAM AI", action: #selector(openWindow), keyEquivalent: "o").target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "q").target = self
    item.menu = menu
    statusItem = item
  }

  private func removeStatusItem() {
    if let item = statusItem { NSStatusBar.system.removeStatusItem(item) }
    statusItem = nil
  }

  @objc private func openWindow() {
    removeStatusItem()
    NSApp.activate(ignoringOtherApps: true)
    for window in NSApp.windows where window is MainFlutterWindow { window.makeKeyAndOrderFront(nil) }
  }

  @objc private func quit() {
    keepRunning = false
    NSApp.terminate(nil)
  }
}
