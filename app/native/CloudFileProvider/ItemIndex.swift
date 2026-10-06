import FileProvider
import Foundation

/// What the extension last saw in the cloud, kept between launches
/// (`<group>/FileProvider/<domain>/index.json`):
/// - every item it reported (to answer `item(for:)` and show thumbnails without the network),
/// - which items each folder held (to tell, on the next look, what was added, changed or removed),
/// - the folders looked into, newest first (the ones the working set keeps up to date),
/// - which asset now holds a file whose content was replaced (it keeps its first identifier).
actor ItemIndex {
  struct Stored: Codable {
    var items: [String: ItemRecord] = [:]
    var children: [String: [String]] = [:]
    var visited: [String] = []
    var aliases: [Int: Int] = [:]
  }

  private var stored = Stored()
  private let url: URL?
  /// Folders keep up to date while among the most recently looked into.
  static let maxVisited = 150

  init(domain: String) {
    if let id = SharedSession.groupID,
      let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    {
      let dir = container.appendingPathComponent("FileProvider/\(domain)", isDirectory: true)
      try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      url = dir.appendingPathComponent("index.json")
    } else {
      url = nil
    }
    if let url, let data = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(Stored.self, from: data) {
      stored = s
    }
  }

  private func save() {
    guard let url, let data = try? JSONEncoder().encode(stored) else { return }
    try? data.write(to: url, options: [.atomic])
  }

  func item(_ identifier: String) -> ItemRecord? { stored.items[identifier] }

  /// The asset holding [identifier]'s content now.
  func asset(for original: Int) -> Int { stored.aliases[original] ?? original }

  /// The identifier a listed asset is known by (its first one, after a replace).
  func identifier(forAsset id: Int) -> Int {
    stored.aliases.first { $0.value == id }?.key ?? id
  }

  func alias(_ original: Int, to asset: Int) {
    if original == asset { stored.aliases.removeValue(forKey: original) } else { stored.aliases[original] = asset }
    save()
  }

  func put(_ record: ItemRecord) {
    stored.items[record.identifier] = record
    if var list = stored.children[record.parent], !list.contains(record.identifier) {
      list.append(record.identifier)
      stored.children[record.parent] = list
    }
    save()
  }

  func remove(_ identifier: String) {
    if let r = stored.items.removeValue(forKey: identifier) {
      stored.children[r.parent]?.removeAll { $0 == identifier }
    }
    // A folder's contents go with it.
    for child in stored.children.removeValue(forKey: identifier) ?? [] { remove(child) }
    stored.visited.removeAll { $0 == identifier }
    save()
  }

  /// [container] holds exactly [records] now: what changed since the last look
  /// (new or different items, and the identifiers that are gone).
  func replaceChildren(of container: String, with records: [ItemRecord]) -> (updated: [ItemRecord], deleted: [String]) {
    let before = Set(stored.children[container] ?? [])
    var updated: [ItemRecord] = []
    for r in records where stored.items[r.identifier] != r {
      updated.append(r)
      stored.items[r.identifier] = r
    }
    let now = Set(records.map(\.identifier))
    let deleted = before.subtracting(now)
    for id in deleted {
      // Moved elsewhere (and seen there already) is not gone.
      if let r = stored.items[id], r.parent != container, now.contains(id) == false, stored.children[r.parent]?.contains(id) == true {
        continue
      }
      stored.items.removeValue(forKey: id)
      for child in stored.children.removeValue(forKey: id) ?? [] { stored.items.removeValue(forKey: child) }
    }
    stored.children[container] = records.map(\.identifier)
    visit(container)
    // Folders seen here are kept up to date too (after the ones looked into).
    for r in records where r.folder && !stored.visited.contains(r.identifier) {
      if stored.visited.count >= Self.maxVisited { break }
      stored.visited.append(r.identifier)
    }
    save()
    return (updated, Array(deleted))
  }

  /// [container] could not be listed: looked at again with the working set.
  func failed(_ container: String) {
    if !stored.visited.contains(container) { stored.visited.insert(container, at: min(1, stored.visited.count)) }
    save()
  }

  func visit(_ container: String) {
    stored.visited.removeAll { $0 == container }
    stored.visited.insert(container, at: 0)
    if stored.visited.count > Self.maxVisited { stored.visited.removeLast(stored.visited.count - Self.maxVisited) }
  }

  /// Folders the working set keeps up to date (the top first).
  var visited: [String] {
    let top = NSFileProviderItemIdentifier.rootContainer.rawValue
    return [top] + stored.visited.filter { $0 != top }
  }

  func forget(_ container: String) {
    stored.visited.removeAll { $0 == container }
    save()
  }
}
