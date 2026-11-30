import AppKit

struct AppRelease: Equatable {
    let version: String
    let pageURL: URL
    let zipURL: URL?
}

enum UpdateError: Error {
    case downloadFailed
    case invalidPackage
    case commandFailed
}

@MainActor
final class Updater {
    private nonisolated static let latestReleaseURL = URL(string: "https://api.github.com/repos/felipeArnold/clipshelf-mac/releases/latest")!
    private nonisolated static let assetName = "ClipShelf.zip"
    private nonisolated static let allowedDownloadHosts = ["github.com", "githubusercontent.com"]

    private(set) var available: AppRelease?
    var onAvailabilityChange: ((AppRelease?) -> Void)?

    private var timer: Timer?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    func start() {
        Task { _ = try? await refresh() }
        let timer = Timer(timeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                _ = try? await self?.refresh()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func handleMenuAction() async {
        if let release = available {
            await promptInstall(release)
            return
        }
        do {
            if let release = try await refresh() {
                await promptInstall(release)
            } else {
                showAlert("ClipShelf está atualizado", "Você está na versão \(Self.currentVersion).")
            }
        } catch {
            showAlert("Não foi possível verificar", "Confira sua conexão e tente de novo.")
        }
    }

    private func refresh() async throws -> AppRelease? {
        let release = try await Self.fetchLatest()
        let newer = release.flatMap { Self.isNewer($0.version, than: Self.currentVersion) ? $0 : nil }
        available = newer
        onAvailabilityChange?(newer)
        return newer
    }

    private func promptInstall(_ release: AppRelease) async {
        let canInstall = release.zipURL != nil && Self.canReplaceBundle
        let alert = NSAlert()
        alert.messageText = "ClipShelf \(release.version) disponível"
        alert.informativeText = "Você está na versão \(Self.currentVersion)."
        alert.addButton(withTitle: canInstall ? "Instalar e reabrir" : "Abrir página da versão")
        alert.addButton(withTitle: "Depois")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        guard canInstall, let zipURL = release.zipURL else {
            NSWorkspace.shared.open(release.pageURL)
            return
        }

        do {
            let parent = Bundle.main.bundleURL.deletingLastPathComponent()
            let staged = try await Self.stageUpdate(from: zipURL, in: parent)
            try Self.relaunch(replacing: Bundle.main.bundleURL, with: staged)
            NSApp.terminate(nil)
        } catch {
            showAlert("Falha ao atualizar", "Baixe a versão manualmente na página da release.")
            NSWorkspace.shared.open(release.pageURL)
        }
    }

    private func showAlert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private static var canReplaceBundle: Bool {
        let bundleURL = Bundle.main.bundleURL
        return bundleURL.pathExtension == "app"
            && FileManager.default.isWritableFile(atPath: bundleURL.deletingLastPathComponent().path)
    }

    private struct GitHubRelease: Decodable {
        struct Asset: Decodable {
            let name: String
            let browserDownloadUrl: URL
        }

        let tagName: String
        let htmlUrl: URL
        let assets: [Asset]
    }

    private nonisolated static func fetchLatest() async throws -> AppRelease? {
        var request = URLRequest(url: latestReleaseURL)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw UpdateError.downloadFailed }
        if http.statusCode == 404 {
            return nil
        }
        guard http.statusCode == 200 else { throw UpdateError.downloadFailed }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let release = try decoder.decode(GitHubRelease.self, from: data)
        let zip = release.assets.first { $0.name == assetName }?.browserDownloadUrl
        return AppRelease(
            version: release.tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV")),
            pageURL: release.htmlUrl,
            zipURL: zip.flatMap { isAllowedDownload($0) ? $0 : nil }
        )
    }

    private nonisolated static func isAllowedDownload(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return allowedDownloadHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    nonisolated static func isNewer(_ candidate: String, than current: String) -> Bool {
        let candidateParts = versionComponents(candidate)
        let currentParts = versionComponents(current)
        for index in 0..<max(candidateParts.count, currentParts.count) {
            let left = index < candidateParts.count ? candidateParts[index] : 0
            let right = index < currentParts.count ? currentParts[index] : 0
            if left != right {
                return left > right
            }
        }
        return false
    }

    private nonisolated static func versionComponents(_ version: String) -> [Int] {
        version
            .drop { $0 == "v" || $0 == "V" }
            .split(separator: ".")
            .map { Int($0.prefix { $0.isNumber }) ?? 0 }
    }

    private nonisolated static func stageUpdate(from zipURL: URL, in parent: URL) async throws -> URL {
        let fileManager = FileManager.default
        let workDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("ClipShelfUpdate-\(UUID().uuidString)", isDirectory: true)
        let extracted = workDirectory.appendingPathComponent("extracted", isDirectory: true)
        try fileManager.createDirectory(at: extracted, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: workDirectory) }

        let (downloaded, response) = try await URLSession.shared.download(from: zipURL)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.downloadFailed }
        let zipFile = workDirectory.appendingPathComponent(assetName)
        try fileManager.moveItem(at: downloaded, to: zipFile)

        try run("/usr/bin/ditto", ["-x", "-k", zipFile.path, extracted.path])

        let newApp = extracted.appendingPathComponent("ClipShelf.app")
        guard let bundle = Bundle(url: newApp),
              bundle.bundleIdentifier == Bundle.main.bundleIdentifier else {
            throw UpdateError.invalidPackage
        }

        let staged = parent.appendingPathComponent(".ClipShelf-update.app", isDirectory: true)
        try? fileManager.removeItem(at: staged)
        try run("/usr/bin/ditto", [newApp.path, staged.path])
        try run("/usr/bin/xattr", ["-cr", staged.path])
        return staged
    }

    private nonisolated static func run(_ executable: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw UpdateError.commandFailed }
    }

    private static func relaunch(replacing current: URL, with staged: URL) throws {
        let script = """
        while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
        rm -rf "$3" && mv "$2" "$3" && open "$3"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", script, "sh",
            String(ProcessInfo.processInfo.processIdentifier),
            staged.path,
            current.path
        ]
        try process.run()
    }
}
