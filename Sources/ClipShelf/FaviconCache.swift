import AppKit
import CryptoKit

@MainActor
final class FaviconCache: ObservableObject {
    static let shared = FaviconCache()

    @Published private(set) var images: [String: NSImage] = [:]

    private var failedHosts: Set<String> = []
    private var loadingHosts: Set<String> = []
    private let directory: URL

    private init() {
        directory = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipShelf", isDirectory: true)
            .appendingPathComponent("favicons", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func load(_ host: String) async {
        guard images[host] == nil,
              !failedHosts.contains(host),
              !loadingHosts.contains(host) else {
            return
        }
        loadingHosts.insert(host)
        defer { loadingHosts.remove(host) }

        let fileURL = directory.appendingPathComponent(fileName(for: host))
        if let data = try? Data(contentsOf: fileURL), let image = NSImage(data: data) {
            images[host] = image
            return
        }

        guard let data = await FaviconFetcher.fetch(host: host), let image = NSImage(data: data) else {
            failedHosts.insert(host)
            return
        }
        try? data.write(to: fileURL, options: .atomic)
        images[host] = image
    }

    private func fileName(for host: String) -> String {
        let digest = SHA256.hash(data: Data(host.utf8)).map { String(format: "%02x", $0) }.joined()
        return String(digest.prefix(32))
    }
}

enum FaviconFetcher {
    private static let maxBytes = 512 * 1024

    static func fetch(host: String) async -> Data? {
        guard let base = URL(string: "https://\(host)/") else { return nil }

        if let iconURL = URL(string: "/favicon.ico", relativeTo: base),
           let data = await imageData(at: iconURL.absoluteURL) {
            return data
        }

        guard let html = await pageHTML(at: base),
              let linkedIcon = linkedIconURL(in: html, base: base) else {
            return nil
        }
        return await imageData(at: linkedIcon)
    }

    private static func imageData(at url: URL) async -> Data? {
        guard let data = await download(url), NSImage(data: data) != nil else { return nil }
        return data
    }

    private static func pageHTML(at url: URL) async -> String? {
        guard let data = await download(url) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private static func download(_ url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              !data.isEmpty,
              data.count <= maxBytes else {
            return nil
        }
        return data
    }

    private static func linkedIconURL(in html: String, base: URL) -> URL? {
        guard let linkRegex = try? NSRegularExpression(pattern: "<link\\b[^>]*>", options: .caseInsensitive) else {
            return nil
        }
        let range = NSRange(html.startIndex..., in: html)
        for match in linkRegex.matches(in: html, range: range) {
            guard let tagRange = Range(match.range, in: html) else { continue }
            let tag = String(html[tagRange])
            guard let rel = attribute("rel", in: tag)?.lowercased(), rel.contains("icon"),
                  let href = attribute("href", in: tag),
                  let url = URL(string: href, relativeTo: base)?.absoluteURL,
                  url.scheme == "https" || url.scheme == "http" else {
                continue
            }
            return url
        }
        return nil
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = "\\b\(name)\\s*=\\s*[\"']([^\"']*)[\"']"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)),
              let valueRange = Range(match.range(at: 1), in: tag) else {
            return nil
        }
        return String(tag[valueRange])
    }
}
