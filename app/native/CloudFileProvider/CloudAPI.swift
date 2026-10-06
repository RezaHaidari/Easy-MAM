import FileProvider
import Foundation

/// Why a cloud call failed, mapped to what Finder / the Files app understands.
enum CloudError: Error, LocalizedError {
  case signedOut
  case http(Int, String?, String)
  case offline(String)
  case invalid(String)

  var errorDescription: String? {
    switch self {
    case .signedOut: return "Sign in to Easy MAM Cloud in the Easy MAM AI app."
    case .http(let status, let detail, let request):
      return detail ?? "Easy MAM Cloud refused \(request) (HTTP \(status))."
    case .offline(let request): return "Easy MAM Cloud can't be reached (\(request))."
    case .invalid(let message): return message
    }
  }

  /// The File Provider error the system shows and retries by.
  var fileProviderError: Error {
    switch self {
    case .signedOut: return NSFileProviderError(.notAuthenticated)
    case .http(401, _, _): return NSFileProviderError(.notAuthenticated)
    case .http(404, _, _): return NSFileProviderError(.noSuchItem)
    case .http(413, _, _), .http(402, _, _): return NSFileProviderError(.insufficientQuota)
    case .http(let s, _, _) where s >= 500 || s == 408 || s == 429: return NSFileProviderError(.serverUnreachable)
    case .offline: return NSFileProviderError(.serverUnreachable)
    default:
      return NSError(
        domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
        userInfo: [NSLocalizedDescriptionKey: errorDescription ?? "Easy MAM Cloud failed."])
    }
  }
}

/// The Easy MAM public API as the app uses it (lib/data/cloud/cloud_api.dart): the project's
/// bearer token and `id_project` on every call, renewed under [SharedSession.locked].
actor CloudAPI {
  static let shared = CloudAPI()

  private nonisolated let http: URLSession = {
    let config = URLSessionConfiguration.default
    config.timeoutIntervalForRequest = 30
    config.httpCookieStorage = nil  // the refresh cookie lives in the shared session
    config.httpShouldSetCookies = false
    return URLSession(configuration: config)
  }()

  private var session: [String: Any]?
  private var sessionRead: Date?
  private var refreshing: Task<Void, Error>?

  // ---- the session ------------------------------------------------------------------------

  /// The stored session, read again whenever the app changed it.
  private func current() throws -> [String: Any] {
    let changed = SharedSession.modified()
    if session == nil || changed != sessionRead {
      session = SharedSession.read()
      sessionRead = changed
    }
    guard let session, session["session"] is [String: Any] else { throw CloudError.signedOut }
    return session
  }

  var server: String? { (try? current())?["server"] as? String }
  var projectID: Int? {
    guard let s = try? current(), let inner = s["session"] as? [String: Any],
      let token = inner["token"] as? [String: Any], let project = token["project"] as? [String: Any]
    else { return nil }
    return (project["idProject"] as? NSNumber)?.intValue
  }

  private func token(_ s: [String: Any]) -> [String: Any]? {
    (s["session"] as? [String: Any])?["token"] as? [String: Any]
  }

  /// A valid access token (renewed when it ends within 30 s).
  private func accessToken() async throws -> String {
    var s = try current()
    if let t = token(s), let expires = ISODate.parse(t["accessTokenExpiration"]),
      expires > Date().addingTimeInterval(30), let access = t["accessToken"] as? String, !access.isEmpty
    {
      return access
    }
    try await refresh(rejected: nil)
    s = try current()
    guard let access = token(s)?["accessToken"] as? String, !access.isEmpty else { throw CloudError.signedOut }
    return access
  }

  /// `Login/RefreshLogin`, one at a time across this process and the app.
  func refresh(rejected: String?) async throws {
    if let refreshing { return try await refreshing.value }
    let task = Task {
      try await SharedSession.locked {
        // The app may have renewed meanwhile: use its tokens.
        self.session = SharedSession.read()
        self.sessionRead = SharedSession.modified()
        guard var s = self.session, var inner = s["session"] as? [String: Any],
          var t = inner["token"] as? [String: Any], let server = s["server"] as? String
        else { throw CloudError.signedOut }
        let access = t["accessToken"] as? String
        if let expires = ISODate.parse(t["accessTokenExpiration"]), expires > Date().addingTimeInterval(60),
          access != rejected
        {
          return
        }
        if let ends = ISODate.parse(t["refreshTokenExpiration"]), ends < Date() { throw CloudError.signedOut }
        let project = (t["project"] as? [String: Any])?["idProject"] ?? 0
        var cookies = inner["cookies"] as? [String: String] ?? [:]
        var request = URLRequest(url: try Self.url(server, "Login/RefreshLogin", ["id_project": "\(project)"]))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !cookies.isEmpty {
          request.setValue(cookies.map { "\($0.key)=\($0.value)" }.joined(separator: "; "), forHTTPHeaderField: "Cookie")
        }
        var body: [String: Any] = [:]
        if let r = t["refreshToken"] as? String, !r.isEmpty { body["refreshToken"] = r }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await self.data(for: request, name: "POST Login/RefreshLogin")
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        Self.keepCookies(response, into: &cookies)
        guard (200..<300).contains(status),
          let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
          if [400, 401, 403].contains(status) {
            try? FileManager.default.removeItem(at: SharedSession.fileURL!)
            self.session = nil
            throw CloudError.signedOut
          }
          throw CloudError.http(status, nil, "POST Login/RefreshLogin")
        }
        let next = (json["token"] as? [String: Any]).flatMap { json["accessToken"] == nil ? $0 : nil } ?? json
        guard next["accessToken"] is String else { throw CloudError.signedOut }
        // The same merge as the app's (cloud_client.dart refresh).
        for (key, value) in next where !(value is NSNull) { t[key] = value }
        t["refreshToken"] = next["refreshToken"] ?? NSNull()
        if next["refreshTokenExpiration"] == nil, let old = (inner["token"] as? [String: Any])?["refreshTokenExpiration"] {
          t["refreshTokenExpiration"] = old
        }
        inner["token"] = t
        if let store = json["storeAuth"], !(store is NSNull) { inner["storeAuth"] = store }
        inner["cookies"] = cookies
        s["session"] = inner
        try SharedSession.write(s)  // before the lock is let go
        self.session = s
        self.sessionRead = SharedSession.modified()
      }
    }
    refreshing = task
    defer { refreshing = nil }
    try await task.value
  }

  private static func keepCookies(_ response: URLResponse, into cookies: inout [String: String]) {
    guard let http = response as? HTTPURLResponse, let url = http.url,
      let headers = http.allHeaderFields as? [String: String]
    else { return }
    for c in HTTPCookie.cookies(withResponseHeaderFields: headers, for: url) {
      if c.value.isEmpty || (c.expiresDate.map { $0 < Date() } ?? false) {
        cookies.removeValue(forKey: c.name)
      } else {
        cookies[c.name] = c.value
      }
    }
  }

  // ---- requests ---------------------------------------------------------------------------

  static func url(_ server: String, _ endpoint: String, _ query: [String: String]) throws -> URL {
    let path = endpoint.hasPrefix("/api/") ? endpoint : "/api/" + endpoint
    guard var c = URLComponents(string: server + path) else { throw CloudError.invalid("Bad server address.") }
    if !query.isEmpty { c.queryItems = (c.queryItems ?? []) + query.map { URLQueryItem(name: $0.key, value: $0.value) } }
    guard let url = c.url else { throw CloudError.invalid("Bad server address.") }
    return url
  }

  /// Reads (and calls that never reached the server) are tried again on a network failure or
  /// a 502/503/504; changes are not repeated once sent.
  private static let safePosts: Set<String> = [
    "Asset/getAssetList", "Asset/getAsset", "Asset/Download", "Bin/createBinIfNotExist",
  ]

  private func data(for request: URLRequest, name: String) async throws -> (Data, URLResponse) {
    do {
      return try await http.data(for: request)
    } catch let error as URLError where error.code != .cancelled {
      throw CloudError.offline(name)
    }
  }

  /// One API call; the decoded JSON (nil for an empty answer).
  @discardableResult
  func call(
    _ method: String, _ endpoint: String, query: [String: Any?] = [:], json: Any? = nil, retried: Bool = false
  ) async throws -> Any? {
    let s = try current()
    guard let server = s["server"] as? String, let project = projectID else { throw CloudError.signedOut }
    let access = try await accessToken()
    var q: [String: String] = ["id_project": "\(project)"]
    for (k, v) in query { if let v { q[k] = "\(v)" } }
    var request = URLRequest(url: try Self.url(server, endpoint, q))
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
    if let json {
      request.httpBody = try JSONSerialization.data(withJSONObject: json, options: [.fragmentsAllowed])
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    } else if method == "POST" || method == "PUT" {
      request.httpBody = Data("{}".utf8)
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    let name = "\(method) \(endpoint)"
    let safe = method == "GET" || Self.safePosts.contains(endpoint)
    let delays: [UInt64] = [400, 1200, 3000]
    var attempt = 0
    while true {
      do {
        let (data, response) = try await self.data(for: request, name: name)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if safe, [502, 503, 504].contains(status), attempt < delays.count {
          try await Task.sleep(nanoseconds: delays[attempt] * 1_000_000)
          attempt += 1
          continue
        }
        if status == 401, !retried {
          try await refresh(rejected: access)
          return try await call(method, endpoint, query: query, json: json, retried: true)
        }
        let body: Any? = data.isEmpty ? nil : (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
        guard (200..<300).contains(status) else {
          let map = body as? [String: Any]
          let detail = (map?["detail"] ?? map?["message"] ?? map?["error"] ?? map?["title"]) as? String
          throw CloudError.http(status, status < 500 ? detail : nil, name)
        }
        return body ?? (data.isEmpty ? nil : String(data: data, encoding: .utf8))
      } catch CloudError.offline(let n) {
        guard safe, attempt < delays.count else { throw CloudError.offline(n) }
        try await Task.sleep(nanoseconds: delays[attempt] * 1_000_000)
        attempt += 1
      }
    }
  }

  /// A server address made absolute (`/api/...` → `<server>/api/...`).
  func absolute(_ url: String) -> URL? {
    if url.hasPrefix("/"), let server { return URL(string: server + url) }
    return URL(string: url)
  }

  /// A request for one of the server's own URLs (media, thumbnails) with the token.
  func authorized(_ url: URL) async throws -> URLRequest {
    var request = URLRequest(url: url)
    if let server, url.absoluteString.hasPrefix(server) {
      request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
    }
    return request
  }

  nonisolated var urlSession: URLSession { http }

  // ---- folders and files ------------------------------------------------------------------

  func bins(parent: Int?) async throws -> [[String: Any]] {
    let data = try await call("GET", "Bin/getSubBinList", query: ["id_parent_bin": parent])
    return data as? [[String: Any]] ?? []
  }

  /// The server takes 10 to 100 files a page.
  static let pageSize = 100

  /// A page of the files directly in [bin] and how many there are.
  func assets(bin: Int, page: Int) async throws -> ([[String: Any]], Int) {
    let data = try await call(
      "POST", "Asset/getAssetList",
      query: [
        "id_parent_bin": bin, "included_bins": false, "parent_name": "", "limit": Self.pageSize,
        "index": page, "pageIndex": page,
      ]) as? [String: Any]
    let list = (data?["assetList"] as? [[String: Any]] ?? []).filter { ($0["type"] as? String) != "Bin" }
    return (list, (data?["totalCount"] as? NSNumber)?.intValue ?? list.count)
  }

  func asset(_ id: Int) async throws -> [String: Any] {
    guard let data = try await call("POST", "Asset/getAsset", query: ["id_asset": id]) as? [String: Any] else {
      throw CloudError.http(404, "This file is no longer in the cloud.", "POST Asset/getAsset")
    }
    return data
  }

  /// The folder [name] in [parent] (0: the top), made when missing; its id.
  func ensureBin(_ name: String, parent: Int) async throws -> Int {
    let data = try await call(
      "POST", "Bin/createBinIfNotExist", query: ["name": name, "id_parent_bin": parent > 0 ? parent : nil])
    guard let id = (data as? NSNumber)?.intValue ?? Int("\(data ?? "")"), id > 0 else {
      throw CloudError.invalid("The folder could not be made in the cloud.")
    }
    return id
  }

  func renameBin(_ id: Int, to name: String) async throws {
    try await call("PUT", "Bin/editBin", query: ["id_bin": id, "new_name": name])
  }

  func moveBins(_ ids: [Int], to parent: Int) async throws {
    try await call("PUT", "Bin/moveBin", query: ["id_parent_bin": parent], json: ids)
  }

  func deleteBin(_ id: Int) async throws {
    try await call("DELETE", "Bin/deleteBin", query: ["id_bin": id])
  }

  func renameAsset(_ id: Int, to name: String, description: String) async throws {
    try await call("POST", "Asset/editAsset", query: ["id_asset": id, "new_name": name, "description": description])
  }

  func moveAssets(_ ids: [Int], to bin: Int) async throws {
    try await call("POST", "Asset/moveAsset", query: ["id_parent_bin": bin], json: ids)
  }

  /// To the project's recycle bin.
  func deleteAssets(_ ids: [Int]) async throws {
    try await call("POST", "Asset/deleteAsset", json: ids)
  }

  /// Where the original can be downloaded.
  func downloadURL(_ id: Int) async throws -> URL {
    let data = try await call("POST", "Asset/Download", query: ["id_asset": id]) as? [String: Any]
    guard let raw = data?["url"] as? String, let url = absolute(raw) else {
      throw CloudError.invalid("The download link is not available.")
    }
    return url
  }

  // ---- uploads ----------------------------------------------------------------------------

  /// Uploads [file] into [bin] as a new asset named [name] (in parts, as the app does), waits
  /// for the server's checks, and returns the new asset's id.
  func upload(_ file: URL, bin: Int, name: String, contentType: String, progress: Progress) async throws -> Int {
    let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue ?? 0
    progress.totalUnitCount = Int64(max(size, 1))
    guard
      let plan = try await call(
        "POST", "FileUpload/direct-upload",
        json: [
          "fileName": name, "sizeBytes": size, "contentType": contentType, "idParentBin": bin, "assetName": name,
          "existingFileAction": 0, "maxThumbnailCount": 40, "minTimeDiffBetweenThumbnails": 10,
        ]) as? [String: Any],
      let sessionID = (plan["sessionId"] as? String) ?? (plan["sessionId"] as? NSNumber)?.stringValue,
      let partSize = (plan["partSizeBytes"] as? NSNumber)?.intValue, partSize > 0
    else { throw CloudError.invalid("The server returned an upload plan this app cannot use.") }
    let operation = (plan["operationId"] as? String) ?? (plan["operationId"] as? NSNumber)?.stringValue ?? ""
    let mode = plan["uploadMode"] as? String ?? "Presigned"
    let template = plan["partContentEndpointTemplate"] as? String
    let session = "FileUpload/direct-upload/\(sessionID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? sessionID)"
    do {
      let handle = try FileHandle(forReadingFrom: file)
      defer { try? handle.close() }
      var tags: [[String: Any]] = []
      var number = 1
      var sent: Int64 = 0
      repeat {
        try Task.checkCancellation()
        let chunk = try handle.read(upToCount: partSize) ?? Data()
        if chunk.isEmpty && number > 1 { break }
        let tag: String
        if mode == "MeteredProxy", let template {
          tag = try await putPart(
            try Self.url(server ?? "", template.replacingOccurrences(of: "{partNumber}", with: "\(number)"),
              ["id_project": "\(projectID ?? 0)"]),
            chunk, auth: true, eTagFromBody: true)
        } else {
          let part = try await call("GET", "\(session)/parts/\(number)") as? [String: Any]
          guard let raw = part?["uploadUrl"] as? String, let url = URL(string: raw) else {
            throw CloudError.invalid("The server returned an invalid upload address.")
          }
          tag = try await putPart(url, chunk, auth: false, eTagFromBody: false)
        }
        tags.append(["partNumber": number, "eTag": tag])
        sent += Int64(chunk.count)
        progress.completedUnitCount = min(sent, progress.totalUnitCount - 1)
        number += 1
      } while sent < Int64(size)
      try await call("POST", "\(session)/complete", json: ["parts": tags])
    } catch {
      _ = try? await call("DELETE", session)
      throw error
    }
    // The server checks the file (type, malware) and finishes it.
    for _ in 0..<600 {
      try Task.checkCancellation()
      let check = try await call("GET", "FileUpload/GetUploadSecurityStatus", query: ["operationId": operation]) as? [String: Any]
      let state = Self.uploadState(check?["status"])
      if check?["errorCode"] as? String == "upload_duplicate_file" {
        throw CloudError.invalid("Easy MAM Cloud already has this file.")
      }
      if state == "Completed", let id = (check?["assetId"] as? NSNumber)?.intValue {
        progress.completedUnitCount = progress.totalUnitCount
        return id
      }
      if ["RejectedFileType", "Infected", "Cancelled", "ScanFailed", "FinalizationFailed", "ManualReview"].contains(state) {
        throw CloudError.invalid((check?["errorDetail"] as? String) ?? "Easy MAM Cloud did not accept this file (\(state)).")
      }
      try await Task.sleep(nanoseconds: 1_000_000_000)
    }
    throw CloudError.invalid("Easy MAM Cloud is still checking this file.")
  }

  private static let states = [
    "PendingValidation", "Validating", "RejectedFileType", "PendingVirusScan", "Scanning", "Clean", "Infected",
    "ScanFailed", "Finalizing", "Completed", "FinalizationFailed", "Cancelled", "ManualReview",
  ]

  static func uploadState(_ value: Any?) -> String {
    if let n = value as? NSNumber { return n.intValue >= 0 && n.intValue < states.count ? states[n.intValue] : "Unknown" }
    let s = "\(value ?? "")"
    return states.first { $0.lowercased() == s.lowercased() } ?? "Unknown"
  }

  /// PUTs one part (with up to four more tries); its ETag.
  private func putPart(_ url: URL, _ bytes: Data, auth: Bool, eTagFromBody: Bool) async throws -> String {
    var request = URLRequest(url: url)
    request.httpMethod = "PUT"
    request.timeoutInterval = 600
    request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
    if auth { request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization") }
    var attempt = 0
    while true {
      do {
        let (data, response) = try await http.upload(for: request, from: bytes)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) {
          let tag =
            eTagFromBody
            ? ((try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["eTag"] as? String)
            : (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "ETag")
          guard let tag, !tag.isEmpty else { throw CloudError.invalid("Storage did not confirm a part.") }
          return tag
        }
        if attempt < 4, status == 408 || status == 429 || status >= 500 {
          attempt += 1
          try await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000)
          continue
        }
        throw CloudError.http(status, nil, "PUT part")
      } catch let error as URLError where error.code != .cancelled && attempt < 4 {
        attempt += 1
        try await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000)
      }
    }
  }
}
