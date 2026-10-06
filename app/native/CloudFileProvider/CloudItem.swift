import FileProvider
import UniformTypeIdentifiers

/// How cloud folders (bins) and files (assets) are named to the system:
/// the top of the project is the root, a folder is `bin-<id>`, a file `asset-<id>`.
/// A file whose content was replaced keeps its first id (see [ItemIndex.aliases]).
enum CloudID {
  case top
  case bin(Int)
  case asset(Int)

  init?(_ identifier: NSFileProviderItemIdentifier) {
    if identifier == .rootContainer { self = .top; return }
    let raw = identifier.rawValue
    if raw.hasPrefix("bin-"), let id = Int(raw.dropFirst(4)) { self = .bin(id); return }
    if raw.hasPrefix("asset-"), let id = Int(raw.dropFirst(6)) { self = .asset(id); return }
    return nil
  }

  var identifier: NSFileProviderItemIdentifier {
    switch self {
    case .top: return .rootContainer
    case .bin(let id): return NSFileProviderItemIdentifier("bin-\(id)")
    case .asset(let id): return NSFileProviderItemIdentifier("asset-\(id)")
    }
  }

  /// The bin to list or add into (0: the top).
  var binID: Int? {
    switch self {
    case .top: return 0
    case .bin(let id): return id
    case .asset: return nil
    }
  }

  static func parent(_ bin: Int?) -> NSFileProviderItemIdentifier {
    guard let bin, bin > 0 else { return .rootContainer }
    return CloudID.bin(bin).identifier
  }
}

/// What the extension remembers of an item (enough to answer `item(for:)` without the
/// network, to show thumbnails, and to tell what changed).
struct ItemRecord: Codable, Equatable {
  var identifier: String
  var parent: String
  var name: String
  var folder: Bool
  var size: Int64
  var created: Date?
  /// Last changed in the cloud (folders have no dates there: when first seen here).
  var modified: Date?
  var thumbnail: String?
  var description: String?
  var writable: Bool
  var ready: Bool
  /// The asset that holds the content now (differs from the identifier's after a replace).
  var asset: Int?

  /// Changes whenever the content does.
  var contentVersion: String { "\(asset ?? 0)|\(size)|\(created?.timeIntervalSince1970 ?? 0)|\(ready)" }
  var metadataVersion: String { "\(name)|\(parent)|\(writable)" }

  /// A folder from `Bin/getSubBinList`.
  static func bin(_ j: [String: Any]) -> ItemRecord? {
    guard let id = (j["id_bin"] as? NSNumber ?? j["id_asset"] as? NSNumber)?.intValue else { return nil }
    let auth = j["auth"] as? [String: Any]
    return ItemRecord(
      identifier: CloudID.bin(id).identifier.rawValue,
      parent: CloudID.parent((j["id_parent_bin"] as? NSNumber)?.intValue).rawValue,
      name: safeName(j["name"] as? String ?? "Folder \(id)"),
      folder: true, size: 0, created: ISODate.parse(j["createDate"]), modified: nil, thumbnail: nil, description: nil,
      writable: (auth?["canWrite"] as? Bool) != false && (j["locked"] as? Bool) != true, ready: true, asset: nil)
  }

  /// A file from `Asset/getAssetList` or `Asset/getAsset`; [identifier]: its stable id when
  /// it replaced another.
  static func asset(_ j: [String: Any], identifier: Int? = nil) -> ItemRecord? {
    guard let id = (j["id_asset"] as? NSNumber)?.intValue else { return nil }
    var name = j["name"] as? String ?? "File \(id)"
    var ext = (j["extension"] as? String ?? "").trimmingCharacters(in: .whitespaces)
    if !ext.isEmpty && !ext.hasPrefix(".") { ext = "." + ext }
    if !ext.isEmpty && !name.lowercased().hasSuffix(ext.lowercased()) { name += ext }
    let status = j["security_status"]
    let state = status == nil || status is NSNull ? "Completed" : CloudAPI.uploadState(status)
    return ItemRecord(
      identifier: CloudID.asset(identifier ?? id).identifier.rawValue,
      parent: CloudID.parent((j["id_parent_bin"] as? NSNumber)?.intValue).rawValue,
      name: safeName(name), folder: false,
      size: (j["file_size"] as? NSNumber)?.int64Value ?? 0,
      created: ISODate.parse(j["createDate"]),
      modified: ISODate.parse(j["lastupdate"]) ?? ISODate.parse(j["createDate"]),
      thumbnail: j["thumbnailUrl"] as? String,
      description: j["description"] as? String, writable: true,
      ready: state == "Completed" || state == "Unknown", asset: id)
  }

  /// No "/" (a path separator) and no empty names.
  static func safeName(_ s: String) -> String {
    let clean = s.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
    return clean.isEmpty ? "Untitled" : clean
  }
}

/// A folder or file as Finder and the Files app see it.
final class CloudItem: NSObject, NSFileProviderItem {
  let record: ItemRecord

  init(_ record: ItemRecord) { self.record = record }

  var itemIdentifier: NSFileProviderItemIdentifier { NSFileProviderItemIdentifier(record.identifier) }
  var parentItemIdentifier: NSFileProviderItemIdentifier { NSFileProviderItemIdentifier(record.parent) }
  var filename: String { record.name }

  var contentType: UTType {
    record.folder ? .folder : (UTType(filenameExtension: (record.name as NSString).pathExtension) ?? .data)
  }

  var documentSize: NSNumber? { record.folder ? nil : NSNumber(value: record.size) }
  var creationDate: Date? { record.created }
  var contentModificationDate: Date? { record.modified ?? record.created }

  var capabilities: NSFileProviderItemCapabilities {
    if record.folder {
      var c: NSFileProviderItemCapabilities = [.allowsReading, .allowsContentEnumerating]
      if record.writable { c.formUnion([.allowsAddingSubItems, .allowsRenaming, .allowsReparenting, .allowsDeleting]) }
      return c
    }
    var c: NSFileProviderItemCapabilities = [.allowsRenaming, .allowsReparenting, .allowsDeleting]
    // Still being checked by the server: listed, but not downloadable yet.
    if record.ready { c.formUnion([.allowsReading, .allowsWriting]) }
    return c
  }

  var itemVersion: NSFileProviderItemVersion {
    NSFileProviderItemVersion(
      contentVersion: Data(record.contentVersion.utf8), metadataVersion: Data(record.metadataVersion.utf8))
  }
}

/// The top of the project.
final class RootItem: NSObject, NSFileProviderItem {
  var itemIdentifier: NSFileProviderItemIdentifier { .rootContainer }
  var parentItemIdentifier: NSFileProviderItemIdentifier { .rootContainer }
  var filename: String { "Easy MAM Cloud" }
  var contentType: UTType { .folder }
  var capabilities: NSFileProviderItemCapabilities { [.allowsReading, .allowsContentEnumerating, .allowsAddingSubItems] }
  var itemVersion: NSFileProviderItemVersion { NSFileProviderItemVersion(contentVersion: Data([1]), metadataVersion: Data([1])) }
}
