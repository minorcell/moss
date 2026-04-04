import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let sessionModel = AgentSessionModel()
    private var notchController: NotchController?
    private var statusBarController: StatusBarController?
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let controller = NotchController(sessionModel: sessionModel)
        notchController = controller
        controller.start()

        let settingsViewModel = MossSettingsViewModel { [weak self] in
            self?.sessionModel.reloadConfiguration()
            self?.notchController?.reloadConfiguration()
        }
        let settingsWindowController = SettingsWindowController(viewModel: settingsViewModel)
        self.settingsWindowController = settingsWindowController

        let statusBarController = StatusBarController(
            onPrimaryAction: { [weak self] in
                self?.notchController?.expandFromStatusItem()
            },
            onOpenSettings: { [weak self] in
                self?.showSettings()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
        self.statusBarController = statusBarController
        statusBarController.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        notchController?.stop()
        statusBarController = nil
        settingsWindowController = nil
    }

    private func showSettings() {
        settingsWindowController?.showAndActivate()
    }
}
