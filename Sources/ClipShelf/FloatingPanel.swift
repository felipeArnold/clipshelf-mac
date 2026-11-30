import AppKit
import SwiftUI

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
    }

    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }
}

@MainActor
final class PanelState: ObservableObject {
    @Published var showToken = 0
}

@MainActor
final class PanelController {
    static let size = NSSize(width: 540, height: 580)

    private let panel = FloatingPanel(size: PanelController.size)
    private let state = PanelState()
    private let store: ClipStore
    private let monitor: PasteboardMonitor

    init(store: ClipStore, monitor: PasteboardMonitor) {
        self.store = store
        self.monitor = monitor

        let view = ClipPanelView(
            store: store,
            state: state,
            onPaste: { [weak self] item in self?.paste(item) },
            onClose: { [weak self] in self?.hide() }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: Self.size)
        panel.contentView = hosting

        NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.hide()
            }
        }
    }

    func toggle() {
        panel.isVisible ? hide() : show()
    }

    func show() {
        position()
        state.showToken += 1
        panel.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [panel] in
            panel.invalidateShadow()
        }
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func position() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let origin = NSPoint(
            x: frame.midX - Self.size.width / 2,
            y: frame.midY - Self.size.height / 2 + frame.height * 0.06
        )
        panel.setFrameOrigin(origin)
    }

    private func paste(_ item: ClipItem) {
        monitor.write(item)
        store.bump(item.id)
        hide()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            Paster.pasteIntoFrontmostApp()
        }
    }
}
