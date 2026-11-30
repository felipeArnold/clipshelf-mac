import AppKit

enum SourceSite {
    private static let chromiumSourceType = NSPasteboard.PasteboardType("org.chromium.source-url")

    private static let safariExpression = "URL of current tab of front window"
    private static let chromiumExpression = "URL of active tab of front window"

    private static let tabExpressions: [String: String] = [
        "com.apple.Safari": safariExpression,
        "com.apple.SafariTechnologyPreview": safariExpression,
        "com.google.Chrome": chromiumExpression,
        "com.brave.Browser": chromiumExpression,
        "com.microsoft.edgemac": chromiumExpression,
        "company.thebrowser.Browser": chromiumExpression,
        "com.vivaldi.Vivaldi": chromiumExpression,
        "com.operasoftware.Opera": chromiumExpression
    ]

    private static let scriptQueue = DispatchQueue(label: "local.clipshelf.sitescript", qos: .utility)

    static func host(from pasteboard: NSPasteboard) -> String? {
        guard let raw = pasteboard.string(forType: chromiumSourceType) else { return nil }
        return host(fromURLString: raw)
    }

    static func isScriptable(bundleID: String) -> Bool {
        tabExpressions[bundleID] != nil
    }

    static func hostFromFrontTab(bundleID: String) async -> String? {
        guard let expression = tabExpressions[bundleID] else { return nil }
        let source = """
        with timeout of 2 seconds
            tell application id "\(bundleID)" to return \(expression)
        end timeout
        """
        let raw: String? = await withCheckedContinuation { continuation in
            scriptQueue.async {
                var error: NSDictionary?
                let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
                continuation.resume(returning: error == nil ? result?.stringValue : nil)
            }
        }
        return raw.flatMap(host(fromURLString:))
    }

    private static func host(fromURLString raw: String) -> String? {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host?.lowercased(),
              host.contains(".") else {
            return nil
        }
        return host
    }
}
