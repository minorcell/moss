import AppKit

@MainActor
final class NotchInteractionMonitor {
    private let windowProvider: () -> NSWindow?
    private let isExpandedProvider: () -> Bool
    private let shouldPreventAutoCollapse: () -> Bool
    private let onCollapseRequest: () -> Void
    private let onEscape: () -> Void

    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?
    private var localPointerMonitor: Any?
    private var globalPointerMonitor: Any?
    private var localKeyMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?
    private var pendingAutoCollapseTask: Task<Void, Never>?
    private let autoCollapseDelay: Duration = .milliseconds(680)

    init(
        windowProvider: @escaping () -> NSWindow?,
        isExpandedProvider: @escaping () -> Bool,
        shouldPreventAutoCollapse: @escaping () -> Bool,
        onCollapseRequest: @escaping () -> Void,
        onEscape: @escaping () -> Void
    ) {
        self.windowProvider = windowProvider
        self.isExpandedProvider = isExpandedProvider
        self.shouldPreventAutoCollapse = shouldPreventAutoCollapse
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

        cancelPendingAutoCollapse()
    }

    func evaluateAutoCollapse() {
        guard isExpandedProvider() else {
            cancelPendingAutoCollapse()
            return
        }

        guard shouldPreventAutoCollapse() == false else {
            cancelPendingAutoCollapse()
            return
        }

        guard let window = windowProvider(), window.isVisible else {
            cancelPendingAutoCollapse()
            return
        }

        if window.frame.contains(NSEvent.mouseLocation) {
            cancelPendingAutoCollapse()
            return
        }

        scheduleAutoCollapse()
    }

    private func handleMouseInteraction() {
        guard isExpandedProvider() else { return }
        guard let window = windowProvider(), window.isVisible else { return }

        let mouseLocation = NSEvent.mouseLocation
        if window.frame.contains(mouseLocation) {
            cancelPendingAutoCollapse()
            return
        }

        scheduleAutoCollapse()
    }

    private func handlePointerMovement() {
        guard isExpandedProvider() else {
            cancelPendingAutoCollapse()
            return
        }

        guard let window = windowProvider(), window.isVisible else {
            cancelPendingAutoCollapse()
            return
        }

        let mouseLocation = NSEvent.mouseLocation
        if window.frame.contains(mouseLocation) {
            cancelPendingAutoCollapse()
            return
        }

        scheduleAutoCollapse()
    }

    private func scheduleAutoCollapse() {
        guard pendingAutoCollapseTask == nil else { return }

        pendingAutoCollapseTask = Task { @MainActor [weak self] in
            guard let self else { return }

            defer {
                self.pendingAutoCollapseTask = nil
            }

            try? await Task.sleep(for: self.autoCollapseDelay)
            guard Task.isCancelled == false else { return }
            guard self.isExpandedProvider() else { return }
            guard self.shouldPreventAutoCollapse() == false else { return }
            guard let window = self.windowProvider(), window.isVisible else { return }

            let mouseLocation = NSEvent.mouseLocation
            guard window.frame.contains(mouseLocation) == false else { return }

            self.onCollapseRequest()
        }
    }

    private func cancelPendingAutoCollapse() {
        pendingAutoCollapseTask?.cancel()
        pendingAutoCollapseTask = nil
    }

    private func handleAppResignedActive() {
        guard isExpandedProvider() else { return }
        scheduleAutoCollapse()
    }
}
