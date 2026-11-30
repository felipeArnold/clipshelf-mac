import AppKit
import SwiftUI

struct ClipPanelView: View {
    @ObservedObject var store: ClipStore
    @ObservedObject var state: PanelState
    var onPaste: (ClipItem) -> Void
    var onClose: () -> Void

    @State private var query = ""
    @State private var selection: UUID?
    @FocusState private var searchFocused: Bool

    private var visible: [ClipItem] {
        let base = query.isEmpty ? store.items : store.items.filter { $0.matches(query) }
        return base.filter(\.pinned) + base.filter { !$0.pinned }
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider().opacity(0.5)
            content
            Divider().opacity(0.5)
            footer
        }
        .frame(width: PanelController.size.width, height: PanelController.size.height)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .onAppear(perform: reset)
        .onChange(of: state.showToken) { _, _ in reset() }
        .onChange(of: query) { _, _ in selection = visible.first?.id }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)

            TextField("Buscar no histórico…", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 17))
                .focused($searchFocused)
                .onKeyPress(phases: [.down, .repeat]) { press in
                    handleKey(press)
                }

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
    }

    @ViewBuilder
    private var content: some View {
        let items = visible
        if items.isEmpty {
            emptyState
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            ClipRow(
                                item: item,
                                index: index,
                                isSelected: selection == item.id,
                                store: store,
                                onPaste: { onPaste(item) },
                                onDelete: { delete(item) }
                            )
                            .id(item.id)
                        }
                    }
                    .padding(8)
                }
                .onChange(of: selection) { _, id in
                    guard let id else { return }
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(id)
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: query.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.tertiary)
            Text(query.isEmpty ? "Nada copiado ainda" : "Nenhum resultado")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            if query.isEmpty {
                Text("Copie algo com ⌘C e ele aparece aqui.")
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 14) {
            hint("↩", "colar")
            hint("⌘P", "fixar")
            hint("⌘⌫", "apagar")
            hint("⌘1–9", "atalho")
            Spacer()
            hint("esc", "fechar")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private func hint(_ keys: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            Text(keys)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            Text(label)
                .font(.system(size: 11))
        }
        .foregroundStyle(.secondary)
    }

    private func reset() {
        query = ""
        selection = visible.first?.id
        DispatchQueue.main.async {
            searchFocused = true
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .downArrow:
            move(1)
            return .handled
        case .upArrow:
            move(-1)
            return .handled
        case .return:
            pasteSelected()
            return .handled
        case .escape:
            onClose()
            return .handled
        case .delete where press.modifiers.contains(.command):
            deleteSelected()
            return .handled
        default:
            break
        }

        guard press.modifiers == .command else { return .ignored }

        if press.characters == "p" {
            togglePinSelected()
            return .handled
        }

        if let number = Int(press.characters), (1 ... 9).contains(number) {
            let items = visible
            if number <= items.count {
                onPaste(items[number - 1])
            }
            return .handled
        }

        return .ignored
    }

    private func move(_ delta: Int) {
        let items = visible
        guard !items.isEmpty else { return }
        let current = items.firstIndex { $0.id == selection } ?? -1
        let next = min(max(current + delta, 0), items.count - 1)
        selection = items[next].id
    }

    private func pasteSelected() {
        guard let item = visible.first(where: { $0.id == selection }) else { return }
        onPaste(item)
    }

    private func togglePinSelected() {
        guard let selection else { return }
        store.togglePin(selection)
    }

    private func deleteSelected() {
        guard let item = visible.first(where: { $0.id == selection }) else { return }
        delete(item)
    }

    private func delete(_ item: ClipItem) {
        let before = visible
        let index = before.firstIndex { $0.id == item.id } ?? 0
        store.delete(item.id)
        let after = visible
        selection = after.isEmpty ? nil : after[min(index, after.count - 1)].id
    }
}

struct ClipRow: View {
    let item: ClipItem
    let index: Int
    let isSelected: Bool
    let store: ClipStore
    let onPaste: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false

    private static let timeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.locale = Locale(identifier: "pt_BR")
        return formatter
    }()

    var body: some View {
        HStack(spacing: 12) {
            AppIconView(bundleID: item.sourceBundleID, host: item.sourceHost)
            preview
            Spacer(minLength: 6)
            trailing
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(minHeight: 54)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(rowFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.45) : .clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: onPaste)
    }

    private var rowFill: Color {
        if isSelected {
            return Color.accentColor.opacity(0.2)
        }
        return hovering ? Color.primary.opacity(0.06) : .clear
    }

    @ViewBuilder
    private var preview: some View {
        switch item.kind {
        case .text:
            Text(item.previewText)
                .font(.system(size: 13))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .image:
            HStack(spacing: 10) {
                if let image = ThumbnailCache.image(for: item, store: store) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text("Imagem · \(Int(image.size.width))×\(Int(image.size.height))")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Imagem indisponível")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var trailing: some View {
        VStack(alignment: .trailing, spacing: 5) {
            if hovering {
                HStack(spacing: 10) {
                    iconButton(item.pinned ? "pin.slash" : "pin") {
                        store.togglePin(item.id)
                    }
                    iconButton("trash", action: onDelete)
                }
            } else {
                HStack(spacing: 5) {
                    if item.pinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                    }
                    Text(Self.timeFormatter.localizedString(for: item.date, relativeTo: Date()))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
            }

            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(minWidth: 52, alignment: .trailing)
    }

    private func iconButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
    }
}

struct AppIconView: View {
    let bundleID: String?
    var host: String?

    @ObservedObject private var favicons = FaviconCache.shared

    var body: some View {
        Group {
            if let host, let favicon = favicons.images[host] {
                Image(nsImage: favicon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(5)
            } else if let icon = AppIcons.icon(for: bundleID) {
                Image(nsImage: icon)
                    .resizable()
            } else {
                Image(systemName: "doc.on.clipboard")
                    .resizable()
                    .scaledToFit()
                    .padding(5)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 30, height: 30)
        .task(id: host) {
            guard let host else { return }
            await favicons.load(host)
        }
    }
}

@MainActor
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = cache[bundleID] {
            return cached
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = icon
        return icon
    }
}

@MainActor
enum ThumbnailCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(for item: ClipItem, store: ClipStore) -> NSImage? {
        guard let name = item.imageFileName else { return nil }
        if let cached = cache.object(forKey: name as NSString) {
            return cached
        }
        guard let url = store.imageURL(for: item), let image = NSImage(contentsOf: url) else {
            return nil
        }
        cache.setObject(image, forKey: name as NSString)
        return image
    }
}
