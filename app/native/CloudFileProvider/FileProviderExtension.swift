import FileProvider
import UniformTypeIdentifiers

/// Easy MAM Cloud in Finder (Locations) and the Files app: the project's folders and files
/// appear at once; a file downloads when opened. Files added there upload, renames, moves
/// and new folders go to the cloud, and deletes move files to the project's recycle bin.
///
/// The app registers the domain when signed in and asks it to look for changes (it signals
/// the working set) while it runs; the extension then lists the folders looked into lately
/// and reports what changed.
final class FileProviderExtension: NSObject, NSFileProviderReplicatedExtension, NSFileProviderThumbnailing {
  let domain: NSFileProviderDomain
  let index: ItemIndex
  let api = CloudAPI.shared

  required init(domain: NSFileProviderDomain) {
    self.domain = domain
    index = ItemIndex(domain: domain.identifier.rawValue)
    super.init()
  }

  func invalidate() {}

  /// Runs [work] and hands its result (or error, as the system understands it) to [done].
  private func run<T>(progress: Progress? = nil, _ work: @escaping () async throws -> T, _ done: @escaping (T?, Error?) -> Void) -> Progress {
    let progress = progress ?? Progress(totalUnitCount: 1)
    let task = Task {
      do {
        let value = try await work()
        progress.completedUnitCount = progress.totalUnitCount
        done(value, nil)
      } catch let error as CloudError {
        done(nil, error.fileProviderError)
      } catch is CancellationError {
        done(nil, NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
      } catch {
        done(nil, error)
      }
    }
    progress.cancellationHandler = { task.cancel() }
    return progress
  }

  // ---- reading -----------------------------------------------------------------------------

  func item(
    for identifier: NSFileProviderItemIdentifier, request: NSFileProviderRequest,
    completionHandler: @escaping (NSFileProviderItem?, Error?) -> Void
  ) -> Progress {
    run(
      {
        switch CloudID(identifier) {
        case .top: return RootItem() as NSFileProviderItem
        case .bin:
          guard let r = await self.index.item(identifier.rawValue) else { throw CloudError.http(404, nil, "item") }
          return CloudItem(r)
        case .asset(let id):
          let current = await self.index.asset(for: id)
          guard let r = ItemRecord.asset(try await self.api.asset(current), identifier: id) else {
            throw CloudError.http(404, nil, "item")
          }
          await self.index.put(r)
          return CloudItem(r)
        case nil: throw CloudError.http(404, nil, "item")
        }
      }, completionHandler)
  }

  /// Everything in [container] now: its folders, then its files (all pages). Folders keep
  /// the date they were first seen (the cloud gives them none).
  func list(_ container: CloudID) async throws -> [ItemRecord] {
    guard let bin = container.binID else { return [] }
    let parent = container.identifier.rawValue
    var records: [ItemRecord] = []
    for j in try await api.bins(parent: bin == 0 ? nil : bin) {
      guard var r = ItemRecord.bin(j) else { continue }
      r.parent = parent
      let known = await index.item(r.identifier)
      r.created = r.created ?? known?.created ?? Date()
      r.modified = r.modified ?? known?.modified ?? r.created
      records.append(r)
    }
    var page = 0
    var seen = Set<Int>()
    while true {
      let (assets, total): ([[String: Any]], Int)
      do {
        (assets, total) = try await api.assets(bin: bin, page: page)
      } catch where bin == 0 {
        break  // the top holds folders; some servers list no files there
      }
      var added = 0
      for j in assets {
        guard let id = (j["id_asset"] as? NSNumber)?.intValue, !seen.contains(id) else { continue }
        seen.insert(id)
        added += 1
        // Only the files of this folder (the top's listing has every file of the project).
        let owner = (j["id_parent_bin"] as? NSNumber)?.intValue ?? 0
        guard owner == bin, let r = ItemRecord.asset(j, identifier: await index.identifier(forAsset: id)) else {
          continue
        }
        records.append(r)
      }
      // The last page, or one with nothing new (a server that repeats pages).
      if assets.isEmpty || added == 0 || seen.count >= total { break }
      page += 1
    }
    return records
  }

  func enumerator(for containerItemIdentifier: NSFileProviderItemIdentifier, request: NSFileProviderRequest) throws
    -> NSFileProviderEnumerator
  {
    if containerItemIdentifier == .workingSet { return WorkingSetEnumerator(self) }
    guard let id = CloudID(containerItemIdentifier), id.binID != nil else { throw NSFileProviderError(.noSuchItem) }
    return FolderEnumerator(self, id)
  }

  func fetchContents(
    for itemIdentifier: NSFileProviderItemIdentifier, version requestedVersion: NSFileProviderItemVersion?,
    request: NSFileProviderRequest, completionHandler: @escaping (URL?, NSFileProviderItem?, Error?) -> Void
  ) -> Progress {
    let progress = Progress(totalUnitCount: 100)
    _ = run(
      progress: progress,
      { () -> (URL, NSFileProviderItem) in
        guard case .asset(let original) = CloudID(itemIdentifier) else { throw CloudError.http(404, nil, "download") }
        let id = await self.index.asset(for: original)
        guard let record = ItemRecord.asset(try await self.api.asset(id), identifier: original) else {
          throw CloudError.http(404, nil, "download")
        }
        await self.index.put(record)
        let source = try await self.api.downloadURL(id)
        let request = try await self.api.authorized(source)
        let temp = try NSFileProviderManager(for: self.domain)?.temporaryDirectoryURL()
          ?? FileManager.default.temporaryDirectory
        let target = temp.appendingPathComponent(UUID().uuidString)
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
          let task = self.api.urlSession.downloadTask(with: request) { file, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let error {
              done.resume(throwing: (error as? URLError)?.code == .cancelled ? CancellationError() : CloudError.offline("download"))
            } else if let file, (200..<300).contains(status) {
              do {
                try FileManager.default.moveItem(at: file, to: target)
                done.resume()
              } catch {
                done.resume(throwing: error)
              }
            } else {
              done.resume(throwing: CloudError.http(status, nil, "download"))
            }
          }
          progress.addChild(task.progress, withPendingUnitCount: 100)
          task.resume()
        }
        return (target, CloudItem(record))
      },
      { result, error in completionHandler(result?.0, result?.1, error) })
    return progress
  }

  // ---- changes made on this device ----------------------------------------------------------

  /// Names Finder and editors make for themselves (not sent to the cloud).
  static func excluded(_ name: String) -> Bool {
    name.hasPrefix(".") || name.hasPrefix("~$") || name == "Icon\r" || name == "desktop.ini" || name == "Thumbs.db"
  }

  private func parentBin(_ identifier: NSFileProviderItemIdentifier) throws -> Int {
    guard let bin = CloudID(identifier)?.binID else { throw CloudError.invalid("Files can be added to folders only.") }
    return bin
  }

  private func mime(_ type: UTType?) -> String { type?.preferredMIMEType ?? "application/octet-stream" }

  func createItem(
    basedOn itemTemplate: NSFileProviderItem, fields: NSFileProviderItemFields, contents url: URL?,
    options: NSFileProviderCreateItemOptions = [], request: NSFileProviderRequest,
    completionHandler: @escaping (NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?) -> Void
  ) -> Progress {
    let name = ItemRecord.safeName(itemTemplate.filename)
    let type = itemTemplate.contentType ?? .data
    if Self.excluded(name) || type.conforms(to: .symbolicLink) || type.conforms(to: .aliasFile)
      || (type.conforms(to: .package) && !type.conforms(to: .folder))
    {
      completionHandler(nil, [], false, NSFileProviderError(.excludedFromSync))
      return Progress()
    }
    let progress = Progress(totalUnitCount: 100)
    return run(
      progress: progress,
      { () -> NSFileProviderItem in
        let parent = try self.parentBin(itemTemplate.parentItemIdentifier)
        if type.conforms(to: .folder) {
          let id = try await self.api.ensureBin(name, parent: parent)
          let record = ItemRecord(
            identifier: CloudID.bin(id).identifier.rawValue, parent: CloudID.parent(parent).rawValue, name: name,
            folder: true, size: 0, created: Date(), thumbnail: nil, description: nil, writable: true, ready: true,
            asset: nil)
          await self.index.put(record)
          return CloudItem(record)
        }
        guard let url else { throw CloudError.invalid("There is nothing to upload.") }
        let upload = Progress(totalUnitCount: 1)
        progress.addChild(upload, withPendingUnitCount: 100)
        let id = try await self.api.upload(url, bin: parent, name: name, contentType: self.mime(type), progress: upload)
        guard let record = ItemRecord.asset(try await self.api.asset(id)) else { throw CloudError.http(404, nil, "upload") }
        await self.index.put(record)
        return CloudItem(record)
      },
      { item, error in completionHandler(item, [], false, error) })
  }

  func modifyItem(
    _ item: NSFileProviderItem, baseVersion version: NSFileProviderItemVersion, changedFields: NSFileProviderItemFields,
    contents newContents: URL?, options: NSFileProviderModifyItemOptions = [], request: NSFileProviderRequest,
    completionHandler: @escaping (NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?) -> Void
  ) -> Progress {
    let progress = Progress(totalUnitCount: 100)
    return run(
      progress: progress,
      { () -> NSFileProviderItem in
        let name = ItemRecord.safeName(item.filename)
        switch CloudID(item.itemIdentifier) {
        case .bin(let id):
          if changedFields.contains(.filename) { try await self.api.renameBin(id, to: name) }
          if changedFields.contains(.parentItemIdentifier) {
            try await self.api.moveBins([id], to: try self.parentBin(item.parentItemIdentifier))
          }
          var record = await self.index.item(item.itemIdentifier.rawValue)
            ?? ItemRecord(
              identifier: item.itemIdentifier.rawValue, parent: item.parentItemIdentifier.rawValue, name: name,
              folder: true, size: 0, created: nil, thumbnail: nil, description: nil, writable: true, ready: true,
              asset: nil)
          record.name = name
          record.parent = item.parentItemIdentifier.rawValue
          await self.index.remove(record.identifier)
          await self.index.put(record)
          return CloudItem(record)
        case .asset(let original):
          var id = await self.index.asset(for: original)
          let parent = try self.parentBin(item.parentItemIdentifier)
          if changedFields.contains(.contents), let newContents {
            // A new version: uploaded as a new asset; the old one goes to the recycle bin.
            let upload = Progress(totalUnitCount: 1)
            progress.addChild(upload, withPendingUnitCount: 90)
            let replacement = try await self.api.upload(
              newContents, bin: parent, name: name, contentType: self.mime(item.contentType), progress: upload)
            try? await self.api.deleteAssets([id])
            await self.index.alias(original, to: replacement)
            id = replacement
          } else {
            if changedFields.contains(.filename) {
              let description = (try? await self.api.asset(id))?["description"] as? String ?? ""
              try await self.api.renameAsset(id, to: name, description: description)
            }
            if changedFields.contains(.parentItemIdentifier) { try await self.api.moveAssets([id], to: parent) }
          }
          guard let record = ItemRecord.asset(try await self.api.asset(id), identifier: original) else {
            throw CloudError.http(404, nil, "modify")
          }
          await self.index.remove(record.identifier)
          await self.index.put(record)
          return CloudItem(record)
        default:
          throw CloudError.invalid("The top of the project can't be changed.")
        }
      },
      // Fields not listed above (dates, tags, extended attributes) stay on this device.
      { item, error in completionHandler(item, [], false, error) })
  }

  func deleteItem(
    identifier: NSFileProviderItemIdentifier, baseVersion version: NSFileProviderItemVersion,
    options: NSFileProviderDeleteItemOptions = [], request: NSFileProviderRequest,
    completionHandler: @escaping (Error?) -> Void
  ) -> Progress {
    run(
      {
        switch CloudID(identifier) {
        case .bin(let id): try await self.api.deleteBin(id)
        case .asset(let original): try await self.api.deleteAssets([await self.index.asset(for: original)])
        default: throw CloudError.invalid("The top of the project can't be deleted.")
        }
        await self.index.remove(identifier.rawValue)
      }, { _, error in completionHandler(error) })
  }

  // ---- thumbnails --------------------------------------------------------------------------

  func fetchThumbnails(
    for itemIdentifiers: [NSFileProviderItemIdentifier], requestedSize size: CGSize,
    perThumbnailCompletionHandler: @escaping (NSFileProviderItemIdentifier, Data?, Error?) -> Void,
    completionHandler: @escaping (Error?) -> Void
  ) -> Progress {
    let progress = Progress(totalUnitCount: Int64(itemIdentifiers.count))
    let task = Task<Void, Never> {
      for identifier in itemIdentifiers {
        if Task.isCancelled { break }
        var data: Data?
        if let r = await index.item(identifier.rawValue), let raw = r.thumbnail, let url = await api.absolute(raw),
          let request = try? await api.authorized(url),
          let (bytes, response) = try? await api.urlSession.data(for: request),
          ((response as? HTTPURLResponse)?.statusCode ?? 0) < 300
        {
          data = bytes
        }
        perThumbnailCompletionHandler(identifier, data, nil)
        progress.completedUnitCount += 1
      }
      completionHandler(nil)
    }
    progress.cancellationHandler = { task.cancel() }
    return progress
  }
}

/// Anchors are the time of the last look (changes are found by looking again).
private func anchorNow() -> NSFileProviderSyncAnchor {
  NSFileProviderSyncAnchor(withUnsafeBytes(of: Date().timeIntervalSince1970) { Data($0) })
}

/// A listing that failed is reported so the system tries again later (not as a folder with
/// nothing in it): the cloud's refusals other than sign-in and "gone" count as out of reach.
private func report(_ error: Error) -> Error {
  guard let cloud = error as? CloudError else { return error }
  switch cloud {
  case .signedOut, .http(401, _, _), .http(404, _, _): return cloud.fileProviderError
  default: return NSFileProviderError(.serverUnreachable)
  }
}

/// One folder's contents.
final class FolderEnumerator: NSObject, NSFileProviderEnumerator {
  let ext: FileProviderExtension
  let container: CloudID

  init(_ ext: FileProviderExtension, _ container: CloudID) {
    self.ext = ext
    self.container = container
  }

  func invalidate() {}

  func enumerateItems(for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage) {
    Task<Void, Never> {
      do {
        let records = try await ext.list(container)
        _ = await ext.index.replaceChildren(of: container.identifier.rawValue, with: records)
        for start in stride(from: 0, to: records.count, by: 200) {
          observer.didEnumerate(records[start..<min(start + 200, records.count)].map(CloudItem.init))
        }
        observer.finishEnumerating(upTo: nil)
      } catch {
        await ext.index.failed(container.identifier.rawValue)
        observer.finishEnumeratingWithError(report(error))
      }
    }
  }

  func enumerateChanges(for observer: NSFileProviderChangeObserver, from anchor: NSFileProviderSyncAnchor) {
    Task<Void, Never> {
      do {
        let records = try await ext.list(container)
        let (updated, deleted) = await ext.index.replaceChildren(of: container.identifier.rawValue, with: records)
        if !updated.isEmpty { observer.didUpdate(updated.map(CloudItem.init)) }
        if !deleted.isEmpty { observer.didDeleteItems(withIdentifiers: deleted.map { NSFileProviderItemIdentifier($0) }) }
        observer.finishEnumeratingChanges(upTo: anchorNow(), moreComing: false)
      } catch {
        observer.finishEnumeratingWithError(report(error))
      }
    }
  }

  func currentSyncAnchor(completionHandler: @escaping (NSFileProviderSyncAnchor?) -> Void) {
    completionHandler(anchorNow())
  }
}

/// What the system keeps up to date: the folders looked into lately, each listed again when
/// the app signals (after its own changes, and every few minutes while it runs).
final class WorkingSetEnumerator: NSObject, NSFileProviderEnumerator {
  let ext: FileProviderExtension

  init(_ ext: FileProviderExtension) { self.ext = ext }

  func invalidate() {}

  func enumerateItems(for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage) {
    observer.finishEnumerating(upTo: nil)
  }

  func enumerateChanges(for observer: NSFileProviderChangeObserver, from anchor: NSFileProviderSyncAnchor) {
    Task<Void, Never> {
      var failure: Error?
      // From the top down through every folder found (the ones looked into lately first),
      // up to [ItemIndex.maxVisited] folders: what Finder shows stays as the cloud has it,
      // whatever this extension remembered before.
      let top = NSFileProviderItemIdentifier.rootContainer.rawValue
      var done = Set<String>()
      var queue = [top] + (await ext.index.visited).filter { $0 != top }
      while !queue.isEmpty, done.count < ItemIndex.maxVisited {
        let raw = queue.removeFirst()
        if done.contains(raw) { continue }
        done.insert(raw)
        let identifier = NSFileProviderItemIdentifier(raw)
        guard let container = CloudID(identifier), container.binID != nil else { continue }
        do {
          let records = try await ext.list(container)
          let (updated, deleted) = await ext.index.replaceChildren(of: raw, with: records)
          if !updated.isEmpty { observer.didUpdate(updated.map(CloudItem.init)) }
          if !deleted.isEmpty { observer.didDeleteItems(withIdentifiers: deleted.map { NSFileProviderItemIdentifier($0) }) }
          queue += records.filter { $0.folder && !done.contains($0.identifier) }.map(\.identifier)
        } catch CloudError.http(404, _, _) {
          // The folder is gone from the cloud.
          await ext.index.remove(raw)
          await ext.index.forget(raw)
          if container.binID != 0 { observer.didDeleteItems(withIdentifiers: [identifier]) }
        } catch {
          failure = error
          break
        }
      }
      if let failure {
        observer.finishEnumeratingWithError(report(failure))
      } else {
        observer.finishEnumeratingChanges(upTo: anchorNow(), moreComing: false)
      }
    }
  }

  func currentSyncAnchor(completionHandler: @escaping (NSFileProviderSyncAnchor?) -> Void) {
    completionHandler(anchorNow())
  }
}
