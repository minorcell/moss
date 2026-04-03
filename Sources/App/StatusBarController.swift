import AppKit

@MainActor
final class StatusBarController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let contextMenu = NSMenu()
    private let onPrimaryAction: () -> Void
    private let onOpenSettings: () -> Void
    private let onQuit: () -> Void

    init(
        onPrimaryAction: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.onPrimaryAction = onPrimaryAction
        self.onOpenSettings = onOpenSettings
        self.onQuit = onQuit
        super.init()
    }

    func start() {
        configureButton()
        configureMenu()
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }

        button.image = MossLogoAsset.statusBarImage(pointSize: 16) ??
            NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Moss")
        button.image?.isTemplate = true
        button.toolTip = "Moss"
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func configureMenu() {
        contextMenu.removeAllItems()

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        contextMenu.addItem(settingsItem)

        contextMenu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Moss",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        contextMenu.addItem(quitItem)
    }

    @objc
    private func handleStatusItemClick(_ sender: Any?) {
        let eventType = NSApp.currentEvent?.type
        if eventType == .rightMouseUp {
            presentContextMenu()
            return
        }

        onPrimaryAction()
    }

    private func presentContextMenu() {
        guard let button = statusItem.button else { return }

        statusItem.menu = contextMenu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc
    private func openSettings() {
        onOpenSettings()
    }

    @objc
    private func quitApp() {
        onQuit()
    }
}
