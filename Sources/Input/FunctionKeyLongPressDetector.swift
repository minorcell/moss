import AppKit

@MainActor
final class FunctionKeyLongPressDetector {
    private let triggerDuration: Duration
    private let onLongPress: () -> Void

    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var pendingTask: Task<Void, Never>?
    private var isFunctionPressed = false
    private var didTriggerCurrentPress = false

    init(triggerDuration: Duration, onLongPress: @escaping () -> Void) {
        self.triggerDuration = triggerDuration
        self.onLongPress = onLongPress
    }

    func start() {
        stop()

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            self?.handle(event: event)
            return event
        }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handle(event: event)
            }
        }
    }

    func stop() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }

        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }

        pendingTask?.cancel()
        pendingTask = nil
        isFunctionPressed = false
        didTriggerCurrentPress = false
    }

    private func handle(event: NSEvent) {
        let isPressed = event.modifierFlags.contains(.function)

        guard isPressed != isFunctionPressed else { return }
        isFunctionPressed = isPressed

        if isPressed {
            startTrackingCurrentPress()
        } else {
            pendingTask?.cancel()
            pendingTask = nil
        }
    }

    private func startTrackingCurrentPress() {
        pendingTask?.cancel()
        didTriggerCurrentPress = false

        pendingTask = Task { [weak self] in
            guard let self else { return }

            try? await Task.sleep(for: triggerDuration)
            guard Task.isCancelled == false else { return }
            guard self.isFunctionPressed, self.didTriggerCurrentPress == false else { return }

            self.didTriggerCurrentPress = true
            self.onLongPress()
        }
    }
}
