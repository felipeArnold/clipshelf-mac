import AppKit
import Carbon.HIToolbox
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ClipStore()
    private var monitor: PasteboardMonitor!
    private var panelController: PanelController!
    private var hotKey: GlobalHotKey?
    private var statusItem: NSStatusItem!
    private var loginItem: NSMenuItem!
    private var updateItem: NSMenuItem!
    private let updater = Updater()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        monitor = PasteboardMonitor(store: store)
        monitor.start()
        panelController = PanelController(store: store, monitor: monitor)

        hotKey = GlobalHotKey(keyCode: kVK_ANSI_V, modifiers: controlKey | cmdKey) { [weak self] in
            self?.panelController.toggle()
        }

        setupStatusItem()

        updater.onAvailabilityChange = { [weak self] release in
            self?.refreshUpdateItem(release)
        }
        updater.start()

        if !Paster.isTrusted {
            Paster.requestTrust()
        }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(
            systemSymbolName: "doc.on.clipboard",
            accessibilityDescription: "ClipShelf"
        )

        let menu = NSMenu()
        menu.addItem(withTitle: "Abrir histórico (⌃⌘V)", action: #selector(openPanel), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Limpar histórico (mantém fixados)", action: #selector(clearHistory), keyEquivalent: "")

        loginItem = menu.addItem(withTitle: "Abrir no login", action: #selector(toggleLogin), keyEquivalent: "")
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off

        menu.addItem(withTitle: "Permissão de acessibilidade…", action: #selector(askAccessibility), keyEquivalent: "")
        updateItem = menu.addItem(withTitle: "Verificar atualizações…", action: #selector(checkForUpdates), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Sair", action: #selector(quit), keyEquivalent: "q")

        menu.items.forEach { $0.target = self }
        statusItem.menu = menu
    }

    @objc private func openPanel() {
        panelController.show()
    }

    @objc private func clearHistory() {
        let alert = NSAlert()
        alert.messageText = "Limpar o histórico?"
        alert.informativeText = "Itens fixados são mantidos."
        alert.addButton(withTitle: "Limpar")
        alert.addButton(withTitle: "Cancelar")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            store.clearUnpinned()
        }
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSSound.beep()
        }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func askAccessibility() {
        Paster.requestTrust()
    }

    @objc private func checkForUpdates() {
        Task { await updater.handleMenuAction() }
    }

    private func refreshUpdateItem(_ release: AppRelease?) {
        updateItem.title = release.map { "Atualizar para v\($0.version)…" } ?? "Verificar atualizações…"
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
