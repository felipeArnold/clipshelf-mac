import AppKit
import CryptoKit

@MainActor
final class ClipStore: ObservableObject {
    @Published private(set) var items: [ClipItem] = []

    private let limit = 300
    private let indexURL: URL
    private let imagesURL: URL

    init() {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipShelf", isDirectory: true)
        indexURL = base.appendingPathComponent("history.json")
        imagesURL = base.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: imagesURL, withIntermediateDirectories: true)
        load()
    }

    func imageURL(for item: ClipItem) -> URL? {
        guard let name = item.imageFileName else { return nil }
        return imagesURL.appendingPathComponent(name)
    }

    func imageData(for item: ClipItem) -> Data? {
        guard let url = imageURL(for: item) else { return nil }
        return try? Data(contentsOf: url)
    }

    @discardableResult
    func addText(_ text: String, source: NSRunningApplication?, host: String? = nil) -> UUID {
        let id: UUID
        if let index = items.firstIndex(where: { $0.kind == .text && $0.text == text }) {
            var existing = items.remove(at: index)
            existing.date = Date()
            existing.sourceName = source?.localizedName ?? existing.sourceName
            existing.sourceBundleID = source?.bundleIdentifier ?? existing.sourceBundleID
            existing.sourceHost = host
            id = existing.id
            items.insert(existing, at: 0)
        } else {
            let item = ClipItem(
                kind: .text,
                text: text,
                sourceName: source?.localizedName,
                sourceBundleID: source?.bundleIdentifier,
                sourceHost: host
            )
            id = item.id
            items.insert(item, at: 0)
        }
        trimAndSave()
        return id
    }

    func setHost(_ host: String, for id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].sourceHost = host
        save()
    }

    @discardableResult
    func addImage(_ data: Data, source: NSRunningApplication?, host: String? = nil) -> UUID {
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let fileName = String(digest.prefix(32)) + ".png"
        let fileURL = imagesURL.appendingPathComponent(fileName)

        if !FileManager.default.fileExists(atPath: fileURL.path) {
            try? data.write(to: fileURL)
        }

        let id: UUID
        if let index = items.firstIndex(where: { $0.imageFileName == fileName }) {
            var existing = items.remove(at: index)
            existing.date = Date()
            if let host {
                existing.sourceHost = host
            }
            id = existing.id
            items.insert(existing, at: 0)
        } else {
            let item = ClipItem(
                kind: .image,
                imageFileName: fileName,
                sourceName: source?.localizedName,
                sourceBundleID: source?.bundleIdentifier,
                sourceHost: host
            )
            id = item.id
            items.insert(item, at: 0)
        }
        trimAndSave()
        return id
    }

    func bump(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items.remove(at: index)
        item.date = Date()
        items.insert(item, at: 0)
        save()
    }

    func togglePin(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].pinned.toggle()
        save()
    }

    func delete(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let removed = items.remove(at: index)
        deleteFile(for: removed)
        save()
    }

    func clearUnpinned() {
        let removed = items.filter { !$0.pinned }
        items.removeAll { !$0.pinned }
        removed.forEach(deleteFile)
        save()
    }

    private func trimAndSave() {
        var kept = 0
        var removed: [ClipItem] = []
        items = items.filter { item in
            if item.pinned {
                return true
            }
            kept += 1
            if kept > limit {
                removed.append(item)
                return false
            }
            return true
        }
        removed.forEach(deleteFile)
        save()
    }

    private func deleteFile(for item: ClipItem) {
        guard let url = imageURL(for: item) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([ClipItem].self, from: data) else {
            return
        }
        items = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}
