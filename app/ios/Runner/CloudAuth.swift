import AuthenticationServices
import Foundation
import Security

#if os(iOS)
  import Flutter
  import UIKit
#else
  import AppKit
  import FlutterMacOS
#endif

/// Easy MAM Cloud sign-in in the system's secure web sheet (ASWebAuthenticationSession: the
/// password is typed into the identity provider's page, never into the app), and the
/// Keychain for the account's tokens (on Macs built only for this computer, a private
/// file: see [useKeychain]). The macOS and iOS runners each have a copy of this
/// file (macos/Runner and ios/Runner); keep them identical.
final class CloudAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
  static let shared = CloudAuth()

  private var session: ASWebAuthenticationSession?
  private var finish: ((Any?) -> Void)?

  /// Opens [url]; finishes with the URL the sign-in returned to (`scheme://…`), nil when
  /// the person closed the sheet or it was cancelled (see [cancel]), or an error.
  func authenticate(_ args: [String: Any], result: @escaping (Any?) -> Void) {
    guard let raw = args["url"] as? String, let url = URL(string: raw),
      let scheme = args["scheme"] as? String
    else {
      result(nil)
      return
    }
    cancel()
    finish = result
    let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { [weak self] callback, error in
      DispatchQueue.main.async {
        guard let self else { return }
        let done = self.finish
        self.finish = nil
        self.session = nil
        if let callback {
          done?(callback.absoluteString)
        } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
          done?(nil)
        } else if let error {
          done?(FlutterError(code: "auth_failed", message: error.localizedDescription, details: nil))
        } else {
          done?(nil)
        }
      }
    }
    session.presentationContextProvider = self
    // A shared session lets the identity provider remember the person between sign-ins.
    session.prefersEphemeralWebBrowserSession = args["ephemeral"] as? Bool ?? false
    self.session = session
    if !session.start() {
      self.session = nil
      finish = nil
      result(FlutterError(code: "auth_unavailable", message: "The sign-in window could not be opened.", details: nil))
    }
  }

  /// Closes the sheet (the sign-in finished another way, e.g. the local return address).
  func cancel() {
    let done = finish
    finish = nil
    session?.cancel()
    session = nil
    done?(nil)
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    #if os(iOS)
      return UIApplication.shared.connectedScenes
        .compactMap { ($0 as? UIWindowScene)?.windows.first { $0.isKeyWindow } }
        .first ?? ASPresentationAnchor()
    #else
      return NSApp.keyWindow ?? NSApp.windows.first { $0.isVisible } ?? ASPresentationAnchor()
    #endif
  }

  // ---- Keychain ------------------------------------------------------------------------

  private static let service = "dev.easymam.cloud"

  #if os(macOS)
    /// On a Mac the Keychain trusts the app that saved an item by its code signature. An
    /// app signed for a team keeps it from version to version, so the Keychain is used.
    /// One signed only for this computer (local builds: "-") gets a new signature with every
    /// build, and macOS would ask for the login password at each launch to let it read its
    /// own item. Those builds keep the session in a file only this user can read instead.
    private static let useKeychain: Bool = {
      var code: SecStaticCode?
      guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &code) == errSecSuccess,
        let code
      else { return false }
      var info: CFDictionary?
      guard
        SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
          == errSecSuccess,
        let values = info as? [String: Any]
      else { return false }
      return values[kSecCodeInfoTeamIdentifier as String] != nil
    }()

    /// ~/Library/Application Support/<bundle id>/secure (0700), one file per key (0600).
    private static func file(_ key: String) -> URL? {
      guard
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
        !key.isEmpty, !key.contains("/"), !key.hasPrefix(".")
      else { return nil }
      let dir = base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "dev.easymam.easyMam")
        .appendingPathComponent("secure", isDirectory: true)
      try? FileManager.default.createDirectory(
        at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      return dir.appendingPathComponent(key)
    }
  #else
    private static let useKeychain = true
    private static func file(_ key: String) -> URL? { nil }
  #endif

  private static func query(_ key: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: key,
    ]
  }

  static func read(_ key: String) -> String? {
    if !useKeychain {
      guard let url = file(key), let data = try? Data(contentsOf: url) else { return nil }
      return String(data: data, encoding: .utf8)
    }
    var q = query(key)
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  @discardableResult
  static func write(_ key: String, _ value: String) -> Bool {
    let data = Data(value.utf8)
    if !useKeychain {
      guard let url = file(key) else { return false }
      do {
        try data.write(to: url, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return true
      } catch {
        return false
      }
    }
    let update: [String: Any] = [kSecValueData as String: data]
    var status = SecItemUpdate(query(key) as CFDictionary, update as CFDictionary)
    if status == errSecItemNotFound {
      var add = query(key)
      add[kSecValueData as String] = data
      // Readable once the device has been unlocked (background uploads after a restart).
      add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      status = SecItemAdd(add as CFDictionary, nil)
    }
    return status == errSecSuccess
  }

  static func delete(_ key: String) {
    if !useKeychain {
      if let url = file(key) { try? FileManager.default.removeItem(at: url) }
      return
    }
    SecItemDelete(query(key) as CFDictionary)
  }

  /// The channel calls this file answers; false when the call is not one of them.
  func handle(_ method: String, _ args: [String: Any], _ result: @escaping (Any?) -> Void) -> Bool {
    switch method {
    case "authenticate":
      authenticate(args, result: result)
    case "cancelAuthentication":
      cancel()
      result(nil)
    case "secureRead":
      result(Self.read(args["key"] as? String ?? ""))
    case "secureWrite":
      result(Self.write(args["key"] as? String ?? "", args["value"] as? String ?? ""))
    case "secureDelete":
      Self.delete(args["key"] as? String ?? "")
      result(nil)
    default:
      return false
    }
    return true
  }
}
