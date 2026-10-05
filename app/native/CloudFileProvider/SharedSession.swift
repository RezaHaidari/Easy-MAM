import Foundation

/// The Easy MAM Cloud session the app and this extension share, in the app group's
/// container (`Session/cloud.session`, the JSON the app writes: `{server, session: {token,
/// storeAuth, profile, cookies}}`).
///
/// The server's refresh tokens work once, so only one process renews at a time: whoever
/// renews takes `cloud.session.lock` (created exclusively; one older than 30 s is left over
/// from a crash and removed), reads the file again — the other process may have renewed
/// meanwhile — and writes the new tokens before letting go. The app (Dart,
/// lib/data/cloud/shared_session.dart) follows the same rules.
enum SharedSession {
  static let fileName = "cloud.session"

  /// The app group (from Info.plist `EMAppGroup`, set by the build).
  static var groupID: String? {
    guard let id = Bundle.main.object(forInfoDictionaryKey: "EMAppGroup") as? String,
      !id.isEmpty, !id.contains("$(")
    else { return nil }
    return id
  }

  /// `<group container>/Session` (made 0700 when missing).
  static var directory: URL? {
    guard let id = groupID,
      let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    else { return nil }
    let dir = container.appendingPathComponent("Session", isDirectory: true)
    try? FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    return dir
  }

  static var fileURL: URL? { directory?.appendingPathComponent(fileName) }

  /// The stored JSON, or nil when signed out.
  static func read() -> [String: Any]? {
    guard let url = fileURL, let data = try? Data(contentsOf: url),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return nil }
    return json
  }

  /// When the file last changed (to notice the app's renewals cheaply).
  static func modified() -> Date? {
    guard let url = fileURL else { return nil }
    return (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
  }

  /// Writes [json] atomically, readable only by this user.
  static func write(_ json: [String: Any]) throws {
    guard let url = fileURL else { throw CloudError.signedOut }
    let data = try JSONSerialization.data(withJSONObject: json)
    try data.write(to: url, options: [.atomic])
    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
  }

  /// Runs [body] holding the renewal lock (waits up to 20 s for the other process).
  static func locked<T>(_ body: () async throws -> T) async throws -> T {
    guard let dir = directory else { return try await body() }
    let lock = dir.appendingPathComponent(fileName + ".lock").path
    let start = Date()
    while true {
      let fd = open(lock, O_CREAT | O_EXCL | O_WRONLY, 0o600)
      if fd >= 0 {
        close(fd)
        break
      }
      let attributes = try? FileManager.default.attributesOfItem(atPath: lock)
      let age = (attributes?[.modificationDate] as? Date).map { -$0.timeIntervalSinceNow } ?? 0
      if age > 30 || Date().timeIntervalSince(start) > 20 {
        unlink(lock)  // left over (the process that held it is gone)
        continue
      }
      try await Task.sleep(nanoseconds: 100_000_000)
    }
    defer { unlink(lock) }
    return try await body()
  }
}

/// ISO 8601 dates as Dart writes them (`2026-10-05T12:00:00.000Z`, sometimes with six
/// fraction digits) and as the server sends them (with or without fraction or zone).
enum ISODate {
  private static let withFraction: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
  }()
  private static let plain = ISO8601DateFormatter()

  static func parse(_ value: Any?) -> Date? {
    guard var s = value as? String, !s.isEmpty else { return nil }
    // Three fraction digits at most; a missing zone is UTC.
    if let dot = s.firstIndex(of: ".") {
      var end = s.index(after: dot)
      while end < s.endIndex, s[end].isNumber { end = s.index(after: end) }
      let digits = s.distance(from: s.index(after: dot), to: end)
      if digits > 3 { s.removeSubrange(s.index(dot, offsetBy: 4)..<end) }
    }
    if !(s.hasSuffix("Z") || s.range(of: #"[+-]\d\d:?\d\d$"#, options: .regularExpression) != nil) { s += "Z" }
    return withFraction.date(from: s) ?? plain.date(from: s)
  }

  static func string(_ date: Date) -> String { withFraction.string(from: date) }
}
