import Foundation

enum ClipKind: String, Codable {
    case text
    case image
}

struct ClipItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: ClipKind
    var text: String?
    var imageFileName: String?
    var date = Date()
    var sourceName: String?
    var sourceBundleID: String?
    var sourceHost: String?
    var pinned = false

    var previewText: String {
        guard let text else { return "" }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(280))
    }

    func matches(_ query: String) -> Bool {
        if let text, text.localizedCaseInsensitiveContains(query) {
            return true
        }
        if let sourceName, sourceName.localizedCaseInsensitiveContains(query) {
            return true
        }
        return kind == .image && "imagem".localizedCaseInsensitiveContains(query)
    }
}
