import BackgroundTasks
import Flutter
import UIKit

/// Keeps the library in step while the app is not open: the system wakes it now and
/// then (refresh: look for new and deleted photos and files; processing, while charging:
/// also prepare them for search). Work runs in Dart: when the app was not running, a
/// headless Flutter engine starts for the task and stops when it is done.
final class BackgroundTasks {
  static let shared = BackgroundTasks()

  static var bundle: String { Bundle.main.bundleIdentifier ?? "dev.easymam.easyMam" }
  static var refreshId: String { "\(bundle).refresh" }
  static var processId: String { "\(bundle).process" }

  private var tasks: [String: BGTask] = [:]
  private var headless: FlutterEngine?
  private var wantRefresh = false
  private var wantProcess = false

  /// Called from application(_:didFinishLaunchingWithOptions:), before launching ends.
  func register() {
    for id in [Self.refreshId, Self.processId] {
      BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { [weak self] task in
        self?.run(task)
      }
    }
  }

  /// The kinds of tasks to ask for (when something is watched).
  func schedule(refresh: Bool, process: Bool) {
    wantRefresh = refresh
    wantProcess = process
    if refresh {
      let request = BGAppRefreshTaskRequest(identifier: Self.refreshId)
      request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
      try? BGTaskScheduler.shared.submit(request)
    } else {
      BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshId)
    }
    if process {
      let request = BGProcessingTaskRequest(identifier: Self.processId)
      request.requiresExternalPower = true
      request.requiresNetworkConnectivity = false
      try? BGTaskScheduler.shared.submit(request)
    } else {
      BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.processId)
    }
  }

  private func kind(of task: BGTask) -> String { task.identifier == Self.processId ? "process" : "refresh" }

  private func run(_ task: BGTask) {
    let kind = kind(of: task)
    tasks[kind] = task
    task.expirationHandler = { [weak self] in
      PlatformServices.shared.sendBackgroundEvent("backgroundTaskExpired", kind)
      // Dart gets a moment to stop at a safe point and say it is done.
      DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self?.finish(kind, success: false) }
    }
    if !PlatformServices.shared.hasDart { startHeadless() }
    PlatformServices.shared.sendBackgroundEvent("backgroundTask", kind)
  }

  /// Dart finished the task.
  func finish(_ kind: String, success: Bool) {
    guard let task = tasks.removeValue(forKey: kind) else { return }
    task.setTaskCompleted(success: success)
    schedule(refresh: wantRefresh, process: wantProcess)  // ask for the next one
    if tasks.isEmpty { stopHeadless() }
  }

  private func startHeadless() {
    guard headless == nil else { return }
    let engine = FlutterEngine(name: "background", project: nil, allowHeadlessExecution: true)
    engine.run()
    GeneratedPluginRegistrant.register(with: engine)
    if let registrar = engine.registrar(forPlugin: "EasyMamPlatformServices") {
      PlatformServices.register(with: registrar)
    }
    headless = engine
  }

  private func stopHeadless() {
    guard let engine = headless else { return }
    headless = nil
    engine.destroyContext()
  }

  /// The app's own engine starts (the user opened it): the background engine ends, and
  /// the tasks it was running end with it.
  func appEngineStarted() {
    guard headless != nil else { return }
    for (kind, task) in tasks {
      task.setTaskCompleted(success: false)
      tasks.removeValue(forKey: kind)
    }
    stopHeadless()
    schedule(refresh: wantRefresh, process: wantProcess)
  }
}
