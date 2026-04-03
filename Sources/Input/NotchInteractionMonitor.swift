import AppKit

@MainActor
final class NotchInteractionMonitor {
    private let windowProvider: () -> NSWindow?
    private let isExpandedProvider: () -> Bool
    private let onCollapseRequest: () -> Void
    private let onEscape: () -> Void

    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?
    private var localPointerMonitor: Any?
    private var globalPointerMonitor: Any?
    private var localKeyMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?
    private var pendingPointerExitTask: Task<Void, Never>?
    private let pointerExitDelay: Duration = .milliseconds(220)

    init(
        windowProvider: @escaping () -> NSWindow?,
        isExpandedProvider: @escaping () -> Bool,
        onCollapseRequest: @escaping () -> Void,
        onEscape: @escaping () -> Void
    ) {
        self.windowProvider = windowProvider
        self.isExpandedProvider = isExpandedProvider
        self.onCollapseRequest = onCollapseRequest
        self.onEscape = onEscape
    }

    func start() {
        stop()

        let mouseEvents: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mouseEvents) { [weak self] event in
            self?.handleMouseInteraction()
            return event
        }

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mouseEvents) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleMouseInteraction()
            }
        }

        let pointerEvents: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]

        localPointerMonitor = NSEvent.addLocalMonitorForEvents(matching: pointerEvents) { [weak self] event in
            self?.handlePointerMovement()
            return event
        }

        globalPointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: pointerEvents) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handlePointerMovement()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            guard self.isExpandedProvider() else { return event }

            if event.keyCode == 53 {
                self.onEscape()
                return nil
            }

            return event
        }

        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleAppResignedActive()
            }
        }
    }

    func stop() {
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }

        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }

        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }

        if let localPointerMonitor {
            NSEvent.removeMonitor(localPointerMonitor)
            self.localPointerMonitor = nil
        }

        if let globalPointerMonitor {
            NSEvent.removeMonitor(globalPointerMonitor)
            self.globalPointerMonitor = nil
        }

        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
            self.resignActiveObserver = nil
        }

        pendingPointerExitTask?.cancel()
        pendingPointerExitTask = nil
    }

    private func handleMouseInteraction() {
        guard isExpandedProvider() else { return }
        guard let window = windowProvider(), window.isVisible else { return }

        let mouseLocation = NSEvent.mouseLocation
        if window.frame.contains(mouseLocation) == false {
            onCollapseRequest()
        }
    }

    private func handlePointerMovement() {
        guard isExpandedProvider() else {
            cancelPendingPointerExit()
            return
        }

        guard let window = windowProvider(), window.isVisible else {
            cancelPendingPointerExit()
            return
        }

        let mouseLocation = NSEvent.mouseLocation
        if window.frame.contains(mouseLocation) {
            cancelPendingPointerExit()
            return
        }

        schedulePointerExit()
    }

    private func schedulePointerExit() {
        guard pendingPointerExitTask == nil else { return }

        pendingPointerExitTask = Task { @MainActor [weak self] in
            guard let self else { return }

            defer {
                self.pendingPointerExitTask = nil
            }

            try? await Task.sleep(for: self.pointerExitDelay)
            guard Task.isCancelled == false else { return }
            guard self.isExpandedProvider() else { return }
            guard let window = self.windowProvider(), window.isVisible else { return }

            let mouseLocation = NSEvent.mouseLocation
            guard window.frame.contains(mouseLocation) == false else { return }

            self.onCollapseRequest()
        }
    }

    private func cancelPendingPointerExit() {
        pendingPointerExitTask?.cancel()
        pendingPointerExitTask = nil
    }

    private func handleAppResignedActive() {
        guard isExpandedProvider() else { return }
        onCollapseRequest()
    }
}
