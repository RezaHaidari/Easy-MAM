import Foundation
import ImageIO
import Photos
import UniformTypeIdentifiers

/// Files and folders the user picked, used where they are: a security-scoped bookmark for
/// each, resolved at every launch and kept accessed while the app runs (iOS gives an app
/// no other lasting access to files outside its container). Nothing is copied.
final class FileAccess {
  static let shared = FileAccess()

  private struct Entry: Codable {
    var path: String
    var bookmark: Data
  }

  private var entries: [Entry] = []
  private var accessed: [String: URL] = [:]
  private let lock = NSLock()

  private var storeURL: URL {
    let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent("file-access.json")
  }

  /// Resolves every bookmark and starts accessing it. Returns the paths that moved
  /// ({"stored", "path"}), so the library can follow them; bookmarks that no longer
  /// resolve (deleted, or the provider was removed) are dropped.
  func restore() -> [[String: String]] {
    lock.lock()
    defer { lock.unlock() }
    if entries.isEmpty, let data = try? Data(contentsOf: storeURL) {
      entries = (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }
    var moved: [[String: String]] = []
    var kept: [Entry] = []
    for var entry in entries {
      var stale = false
      guard let url = try? URL(resolvingBookmarkData: entry.bookmark, options: [], bookmarkDataIsStale: &stale) else {
        continue
      }
      if accessed[url.path] == nil {
        _ = url.startAccessingSecurityScopedResource()
        accessed[url.path] = url
      }
      if stale, let fresh = try? url.bookmarkData() { entry.bookmark = fresh }
      if url.path != entry.path {
        moved.append(["stored": entry.path, "path": url.path])
        entry.path = url.path
      }
      kept.append(entry)
    }
    entries = kept
    save()
    return moved
  }

  /// Keeps access to [url] (picked, dropped or opened in place) from now on.
  @discardableResult
  func remember(_ url: URL) -> Bool {
    let scoped = url.startAccessingSecurityScopedResource()
    guard let bookmark = try? url.bookmarkData() else {
      if scoped { url.stopAccessingSecurityScopedResource() }
      return false
    }
    lock.lock()
    defer { lock.unlock() }
    if accessed[url.path] == nil {
      accessed[url.path] = url
    } else if scoped {
      url.stopAccessingSecurityScopedResource()
    }
    entries.removeAll { $0.path == url.path }
    entries.append(Entry(path: url.path, bookmark: bookmark))
    save()
    return true
  }

  /// Gives up access to [path] (a source the user removed).
  func forget(_ path: String) {
    lock.lock()
    defer { lock.unlock() }
    accessed.removeValue(forKey: path)?.stopAccessingSecurityScopedResource()
    entries.removeAll { $0.path == path }
    save()
  }

  private func save() {
    if let data = try? JSONEncoder().encode(entries) { try? data.write(to: storeURL, options: .atomic) }
  }
}

/// Reads through a file coordinator, which downloads iCloud-only files first.
func coordinatedRead(_ url: URL, _ body: (URL) -> Void) {
  var error: NSError?
  NSFileCoordinator().coordinate(readingItemAt: url, options: [.withoutChanges], error: &error) { body($0) }
}

/// Photos the engine does not decode (HEIC, RAW …) as high-quality JPEG, metadata
/// (orientation included) kept.
func convertToJPEG(_ source: URL, _ target: URL) -> Bool {
  guard let src = CGImageSourceCreateWithURL(source as CFURL, nil),
    let dst = CGImageDestinationCreateWithURL(target as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
  else { return false }
  var props = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]) ?? [:]
  props[kCGImageDestinationLossyCompressionQuality] = 0.95
  CGImageDestinationAddImageFromSource(dst, src, 0, props as CFDictionary)
  return CGImageDestinationFinalize(dst)
}

/// The user's Photos library, read where it is: items are referenced by their local
/// identifier; their thumbnail is drawn by Photos, and the original is written to a file
/// only while it is analysed or viewed.
final class PhotosLibrary: NSObject, PHPhotoLibraryChangeObserver {
  static let shared = PhotosLibrary()

  /// Called when the library changes while the app runs (watching is on).
  var onChange: (() -> Void)?
  private var observing = false

  static func access(_ status: PHAuthorizationStatus) -> String {
    switch status {
    case .authorized: return "full"
    case .limited: return "limited"
    case .denied, .restricted: return "denied"
    default: return "notDetermined"
    }
  }

  func access(request: Bool, completion: @escaping (String) -> Void) {
    let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    if status == .notDetermined && request {
      PHPhotoLibrary.requestAuthorization(for: .readWrite) { s in
        DispatchQueue.main.async { completion(Self.access(s)) }
      }
    } else {
      completion(Self.access(status))
    }
  }

  var canRead: Bool {
    let s = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    return s == .authorized || s == .limited
  }

  func setWatching(_ on: Bool) {
    if on && !observing && canRead {
      PHPhotoLibrary.shared().register(self)
      observing = true
    } else if !on && observing {
      PHPhotoLibrary.shared().unregisterChangeObserver(self)
      observing = false
    }
  }

  func photoLibraryDidChange(_ changeInstance: PHChange) { onChange?() }

  static func describe(_ asset: PHAsset, withName: Bool = true) -> [String: Any] {
    var out: [String: Any] = [
      "id": asset.localIdentifier,
      "video": asset.mediaType == .video,
      "width": asset.pixelWidth,
      "height": asset.pixelHeight,
      "duration": asset.duration,
    ]
    if let d = asset.creationDate { out["created"] = Int(d.timeIntervalSince1970 * 1000) }
    if let d = asset.modificationDate { out["modified"] = Int(d.timeIntervalSince1970 * 1000) }
    if withName, let name = PHAssetResource.assetResources(for: asset).first?.originalFilename { out["name"] = name }
    return out
  }

  private static func mediaOptions() -> PHFetchOptions {
    let options = PHFetchOptions()
    options.predicate = NSPredicate(
      format: "mediaType == %d || mediaType == %d", PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
    return options
  }

  private func currentToken() -> String? {
    let token = PHPhotoLibrary.shared().currentChangeToken
    return (try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true))?.base64EncodedString()
  }

  /// Every image and video (newest first), or the changes since [token]:
  /// {"added", "changed": [asset], "removed": [id], "token", "reset"}. "reset" means the
  /// token was too old and "added" lists everything.
  func changes(since token: String?) -> [String: Any] {
    guard canRead else { return ["added": [], "changed": [], "removed": [], "reset": true] }
    if let token,
      let data = Data(base64Encoded: token),
      let since = try? NSKeyedUnarchiver.unarchivedObject(ofClass: PHPersistentChangeToken.self, from: data),
      let result = try? PHPhotoLibrary.shared().fetchPersistentChanges(since: since)
    {
      var inserted = Set<String>(), updated = Set<String>(), deleted = Set<String>()
      for change in result {
        guard let details = try? change.changeDetails(for: .asset) else { continue }
        inserted.formUnion(details.insertedLocalIdentifiers)
        updated.formUnion(details.updatedLocalIdentifiers)
        deleted.formUnion(details.deletedLocalIdentifiers)
      }
      inserted.subtract(deleted)
      updated.subtract(deleted)
      updated.subtract(inserted)
      func assets(_ ids: Set<String>) -> [[String: Any]] {
        guard !ids.isEmpty else { return [] }
        var out: [[String: Any]] = []
        PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: Self.mediaOptions()).enumerateObjects { a, _, _ in
          out.append(Self.describe(a))
        }
        return out
      }
      return [
        "added": assets(inserted), "changed": assets(updated), "removed": Array(deleted),
        "token": currentToken() as Any, "reset": false,
      ]
    }
    var all: [[String: Any]] = []
    PHAsset.fetchAssets(with: Self.mediaOptions()).enumerateObjects { a, _, _ in all.append(Self.describe(a)) }
    return ["added": all, "changed": [], "removed": [], "token": currentToken() as Any, "reset": true]
  }

  func assets(_ ids: [String]) -> [[String: Any]] {
    guard canRead, !ids.isEmpty else { return [] }
    var byId: [String: [String: Any]] = [:]
    PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { a, _, _ in
      byId[a.localIdentifier] = Self.describe(a)
    }
    return ids.compactMap { byId[$0] }
  }

  /// User albums: {"name", "ids"} (the folders view shows them as folders).
  func albums() -> [[String: Any]] {
    guard canRead else { return [] }
    var out: [[String: Any]] = []
    PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil).enumerateObjects { c, _, _ in
      var ids: [String] = []
      PHAsset.fetchAssets(in: c, options: Self.mediaOptions()).enumerateObjects { a, _, _ in ids.append(a.localIdentifier) }
      if !ids.isEmpty { out.append(["name": c.localizedTitle ?? "", "ids": ids]) }
    }
    return out
  }

  /// A JPEG of the asset at [maxSide] (posters), drawn by Photos (downloads from iCloud if needed).
  func thumbnail(_ id: String, to output: URL, maxSide: Int, completion: @escaping (Bool) -> Void) {
    guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
      return completion(false)
    }
    let options = PHImageRequestOptions()
    options.deliveryMode = .highQualityFormat
    options.resizeMode = .exact
    options.isNetworkAccessAllowed = true
    let scale = Double(maxSide) / Double(max(1, max(asset.pixelWidth, asset.pixelHeight)))
    let size = CGSize(width: Double(asset.pixelWidth) * min(1, scale), height: Double(asset.pixelHeight) * min(1, scale))
    PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: options) {
      image, info in
      if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
      guard let data = image?.jpegData(compressionQuality: 0.85) else { return completion(false) }
      try? FileManager.default.createDirectory(
        at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
      completion((try? data.write(to: output, options: .atomic)) != nil)
    }
  }

  /// Writes the asset's current version (edits included) to a file in [directory] named
  /// [baseName]: videos as they are, photos as JPEG (HEIC, RAW … converted). Downloads
  /// from iCloud when needed, reporting progress. Returns the file path.
  func materialize(
    _ id: String, into directory: URL, baseName: String, progress: @escaping (Double) -> Void,
    completion: @escaping (String?) -> Void
  ) {
    guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
      return completion(nil)
    }
    let resources = PHAssetResource.assetResources(for: asset)
    let video = asset.mediaType == .video
    let preferred: [PHAssetResourceType] = video ? [.fullSizeVideo, .video] : [.fullSizePhoto, .photo]
    guard let resource = preferred.lazy.compactMap({ t in resources.first { $0.type == t } }).first ?? resources.first
    else { return completion(nil) }
    let ext = (resource.originalFilename as NSString).pathExtension.lowercased()
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let raw = directory.appendingPathComponent("\(baseName).part.\(ext.isEmpty ? "dat" : ext)")
    try? FileManager.default.removeItem(at: raw)
    let options = PHAssetResourceRequestOptions()
    options.isNetworkAccessAllowed = true
    options.progressHandler = { p in progress(p) }
    PHAssetResourceManager.default().writeData(for: resource, toFile: raw, options: options) { error in
      if error != nil {
        try? FileManager.default.removeItem(at: raw)
        return completion(nil)
      }
      let keep = video || ["jpg", "jpeg", "png"].contains(ext)
      let final = directory.appendingPathComponent("\(baseName).\(keep ? (ext.isEmpty ? "mov" : ext) : "jpg")")
      try? FileManager.default.removeItem(at: final)
      let ok = keep ? (try? FileManager.default.moveItem(at: raw, to: final)) != nil : convertToJPEG(raw, final)
      if !keep { try? FileManager.default.removeItem(at: raw) }
      completion(ok ? final.path : nil)
    }
  }
}
