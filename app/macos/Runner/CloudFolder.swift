import FileProvider
import Foundation
import Security

#if os(iOS)
  import Flutter
  import UIKit
#else
  import AppKit
  import FlutterMacOS
#endif

/// "Easy MAM Cloud" in Finder (Locations) and the Files app: the File Provider domain the
/// CloudFileProvider extension serves, and the session file it shares with the app.
/// The macOS and iOS runners each have a copy of this file; keep them identical.
enum CloudFolder {
  /// The app group (Info.plist `EMAppGroup`, set by the build).
  static var groupID: String? {
    guard let id = Bundle.main.object(forInfoDictionaryKey: "EMAppGroup") as? String,
      !id.isEmpty, !id.contains("$(")
    else { return nil }
    return id
  }

  /// `<group container>/Session`, where the app and the extension keep `cloud.session`.
  /// The first time, a session saved the older way (a private file on the Mac, the Keychain
  /// on iOS) moves in, so nobody has to sign in again.
  static func sessionDirectory() -> URL? {
    guard let id = groupID,
      let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    else { return nil }
    let dir = container.appendingPathComponent("Session", isDirectory: true)
    let fm = FileManager.default
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let target = dir.appendingPathComponent("cloud.session")
    if !fm.fileExists(atPath: target.path) {
      if let old = CloudAuth.read("cloud.session") {
        try? Data(old.utf8).write(to: target, options: [.atomic])
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        CloudAuth.delete("cloud.session")
      }
    }
    return dir
  }

  static func domain(project: Int) -> NSFileProviderDomain {
    NSFileProviderDomain(
      identifier: NSFileProviderDomainIdentifier("easymam-p\(project)"), displayName: "Easy MAM")
  }

  /// Shows the folder for [project] (signed in, and turned on), or removes it (null). A
  /// folder of another project is removed; downloaded files and changes not yet sent are
  /// kept by the system in a recovery folder.
  static func sync(project: Int?, result: @escaping (Any?) -> Void) {
    NSFileProviderManager.getDomainsWithCompletionHandler { domains, error in
      if let error {
        DispatchQueue.main.async { result(FlutterError(code: "domains", message: error.localizedDescription, details: nil)) }
        return
      }
      let wanted = project.map { domain(project: $0) }
      let group = DispatchGroup()
      var failure: Error?
      for d in domains where d.identifier != wanted?.identifier {
        group.enter()
        remove(d) { e in
          failure = failure ?? e
          group.leave()
        }
      }
      if let wanted, !domains.contains(where: { $0.identifier == wanted.identifier }) {
        group.enter()
        NSFileProviderManager.add(wanted) { e in
          failure = failure ?? e
          group.leave()
        }
      }
      group.notify(queue: .main) {
        if let failure {
          result(FlutterError(code: "domain", message: failure.localizedDescription, details: nil))
        } else {
          result(wanted != nil)
        }
      }
    }
  }

  private static func remove(_ d: NSFileProviderDomain, done: @escaping (Error?) -> Void) {
    #if os(macOS)
      NSFileProviderManager.remove(d, mode: .preserveDownloadedUserData) { _, e in done(e) }
    #else
      NSFileProviderManager.remove(d) { e in done(e) }
    #endif
  }

  /// Asks the extension to look again (after the app's own changes, or every few minutes).
  static func signal(project: Int, result: @escaping (Any?) -> Void) {
    guard let manager = NSFileProviderManager(for: domain(project: project)) else {
      result(false)
      return
    }
    manager.signalEnumerator(for: .workingSet) { _ in DispatchQueue.main.async { result(true) } }
  }

  /// Where the folder is on this device (and, on a Mac, shows it in Finder).
  static func reveal(project: Int, open: Bool, result: @escaping (Any?) -> Void) {
    guard let manager = NSFileProviderManager(for: domain(project: project)) else {
      result(nil)
      return
    }
    manager.getUserVisibleURL(for: .rootContainer) { url, error in
      DispatchQueue.main.async {
        guard let url else {
          result(error.map { FlutterError(code: "reveal", message: $0.localizedDescription, details: nil) })
          return
        }
        if open {
          #if os(macOS)
            NSWorkspace.shared.open(url)
          #else
            // The Files app at this location.
            if let files = URL(string: "shareddocuments://" + url.path) { UIApplication.shared.open(files) }
          #endif
        }
        result(url.path)
      }
    }
  }

  /// Whether the person has the folder turned on: on a Mac, a new one stays off until it is
  /// turned on in System Settings (General → Login Items & Extensions → File Providers); on
  /// iOS it can be turned off in the Files app.
  static func enabled(project: Int, result: @escaping (Any?) -> Void) {
    NSFileProviderManager.getDomainsWithCompletionHandler { domains, _ in
      let d = domains.first { $0.identifier == domain(project: project).identifier }
      #if os(macOS)
        let on = d.map { $0.userEnabled && !$0.isDisconnected } ?? false
      #else
        let on = d?.userEnabled ?? false
      #endif
      DispatchQueue.main.async { result(on) }
    }
  }

  /// Opens where the folder is turned on (System Settings on a Mac).
  static func openSettings(result: @escaping (Any?) -> Void) {
    #if os(macOS)
      let pane = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!
      result(NSWorkspace.shared.open(pane))
    #else
      result(UIApplication.shared.canOpenURL(URL(string: "shareddocuments://")!)
        ? { UIApplication.shared.open(URL(string: "shareddocuments://")!); return true }() : false)
    #endif
  }

  /// The channel calls this file answers; false when the call is not one of them.
  static func handle(_ method: String, _ args: [String: Any], _ result: @escaping (Any?) -> Void) -> Bool {
    let project = (args["project"] as? NSNumber)?.intValue
    switch method {
    case "cloudSessionDirectory":
      result(sessionDirectory()?.path)
    case "cloudFolderSync":
      sync(project: (args["enabled"] as? Bool ?? false) ? project : nil, result: result)
    case "cloudFolderSignal":
      if let project { signal(project: project, result: result) } else { result(false) }
    case "cloudFolderEnabled":
      if let project { enabled(project: project, result: result) } else { result(false) }
    case "cloudFolderSettings":
      openSettings(result: result)
    case "cloudFolderReveal":
      if let project { reveal(project: project, open: args["open"] as? Bool ?? true, result: result) } else { result(nil) }
    default:
      return false
    }
    return true
  }
}
