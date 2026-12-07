import Cocoa
import FlutterMacOS
import XCTest
@testable import Easy_MAM_AI

class RunnerTests: XCTestCase {
  @MainActor
  func testMinimizedPanelUsesLiveViewAndRestoresDesktopFrame() throws {
    let app = try XCTUnwrap(NSApp.delegate as? AppDelegate)
    let main = try XCTUnwrap(app.mainFlutterWindow)
    let controller = try XCTUnwrap(main.contentViewController as? FlutterViewController)
    let frame = main.frame
    let minimized = expectation(forNotification: NSWindow.didMiniaturizeNotification, object: main)
    main.miniaturize(nil)
    wait(for: [minimized], timeout: 5)
    let button = try XCTUnwrap(app.statusItem?.button)
    let icon = try XCTUnwrap(button.image)
    XCTAssertTrue(icon.isTemplate)
    XCTAssertEqual(icon.size, NSSize(width: 19, height: 19))
    let mask = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(icon.tiffRepresentation)))
    // The top arm is solid, while the central hole and the corners remain clear.
    func alpha(_ x: Double, _ y: Double) throws -> CGFloat {
      try XCTUnwrap(mask.colorAt(x: Int(x * Double(mask.pixelsWide)), y: Int(y * Double(mask.pixelsHigh)))).alphaComponent
    }
    XCTAssertGreaterThan(try alpha(0.5, 0.25), 0.9)
    XCTAssertLessThan(try alpha(0.5, 0.62), 0.1)
    XCTAssertLessThan(try alpha(0.12, 0.12), 0.1)
    button.performClick(nil)
    let panel = try XCTUnwrap(controller.view.window as? NSPanel)
    XCTAssertTrue(main.isMiniaturized)
    XCTAssertTrue(panel.isVisible)
    XCTAssertLessThanOrEqual(panel.frame.width, 452)
    XCTAssertLessThanOrEqual(panel.frame.height, 600)
    XCTAssertGreaterThan(panel.contentView!.bounds.width, 300)
    XCTAssertTrue(panel.screen!.visibleFrame.contains(panel.frame))
    let root = try XCTUnwrap(panel.contentView?.superview)
    let closeControl = NSPoint(x: root.bounds.maxX - 20, y: root.isFlipped ? 20 : root.bounds.maxY - 20)
    let hit = try XCTUnwrap(root.hitTest(closeControl))
    XCTAssertTrue(hit === controller.view || hit.isDescendant(of: controller.view),
                  "The native title bar must let the compact window controls receive clicks")

    button.performClick(nil)
    XCTAssertFalse(panel.isVisible)
    button.performClick(nil)
    XCTAssertTrue(panel.isVisible)
    let restored = expectation(forNotification: NSWindow.didDeminiaturizeNotification, object: main)
    main.deminiaturize(nil)
    wait(for: [restored], timeout: 5)
    XCTAssertTrue(controller.view.window === main)
    XCTAssertFalse(panel.isVisible)
    XCTAssertNil(app.statusItem)
    XCTAssertEqual(main.frame, frame)

    // Closing a watched library used to expose only Open and Quit.
    let keepRunning = app.keepRunning
    app.keepRunning = true
    defer { app.keepRunning = keepRunning }
    main.close()
    let backgroundButton = try XCTUnwrap(app.statusItem?.button)
    backgroundButton.performClick(nil)
    XCTAssertFalse(main.isVisible)
    XCTAssertTrue(controller.view.window is NSPanel)
    _ = app.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true)
    XCTAssertTrue(controller.view.window === main)
    XCTAssertTrue(main.isVisible)
    XCTAssertEqual(main.frame, frame)
  }
}
