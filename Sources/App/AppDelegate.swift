import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notchController: NotchController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let controller = NotchController()
        notchController = controller
        controller.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        notchController?.stop()
    }
}
