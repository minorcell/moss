import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let terminationGracePeriod: Duration = .milliseconds(250)

    private let subprocessSupervisor = SubprocessSupervisor()
    private lazy var sessionModel = AgentSessionModel(
        subprocessSupervisor: subprocessSupervisor
    )
    private var notchController: NotchController?
    private var statusBarController: StatusBarController?
    private var settingsViewModel: MossSettingsViewModel?
    private var settingsWindowController: SettingsWindowController?
    private var isTerminationInProgress = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let controller = NotchController(sessionModel: sessionModel)
        notchController = controller
        controller.start()

        let settingsViewModel = MossSettingsViewModel(
            subprocessSupervisor: subprocessSupervisor
        ) { [weak self] in
            self?.sessionModel.reloadConfiguration()
            self?.notchController?.reloadConfiguration()
        }
        self.settingsViewModel = settingsViewModel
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

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if isTerminationInProgress {
            return .terminateLater
        }

        isTerminationInProgress = true
        prepareForTermination()

        Task {
            await self.subprocessSupervisor.terminateAll(
                policy: .termThenKill(grace: Self.terminationGracePeriod)
            )

            await MainActor.run {
                self.isTerminationInProgress = false
                sender.reply(toApplicationShouldTerminate: true)
            }
        }

        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        prepareForTermination()
        notchController?.stop()
        statusBarController = nil
        settingsViewModel = nil
        settingsWindowController = nil
    }

    private func showSettings() {
        settingsWindowController?.showAndActivate()
    }

    private func prepareForTermination() {
        sessionModel.shutdown()
        settingsViewModel?.stopVoice()
    }
}
