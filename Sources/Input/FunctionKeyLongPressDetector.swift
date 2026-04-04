import AppKit

@MainActor
final class FunctionKeyLongPressDetector {
    private let triggerMode: KeyboardTriggerMode
    private let triggerDuration: Duration
    private let onLongPress: () -> Void

    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var pendingTask: Task<Void, Never>?
    private var isTriggerPressed = false
    private var didTriggerCurrentPress = false

    init(
        triggerMode: KeyboardTriggerMode,
        triggerDuration: Duration,
        onLongPress: @escaping () -> Void
    ) {
        self.triggerMode = triggerMode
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
        isTriggerPressed = false
        didTriggerCurrentPress = false
    }

    private func handle(event: NSEvent) {
        let isPressed = isTriggerPressedInEvent(event)

        guard isPressed != isTriggerPressed else { return }
        isTriggerPressed = isPressed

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

        if triggerDuration == .zero {
            didTriggerCurrentPress = true
            onLongPress()
            return
        }

        pendingTask = Task { [weak self] in
            guard let self else { return }

            try? await Task.sleep(for: triggerDuration)
            guard Task.isCancelled == false else { return }
            guard self.isTriggerPressed, self.didTriggerCurrentPress == false else { return }

            self.didTriggerCurrentPress = true
            self.onLongPress()
        }
    }

    private func isTriggerPressedInEvent(_ event: NSEvent) -> Bool {
        switch triggerMode {
        case .disabled:
            return false
        case .functionKey:
            return event.modifierFlags.contains(.function)
        case .optionKey:
            return event.modifierFlags.contains(.option)
        case .controlKey:
            return event.modifierFlags.contains(.control)
        }
    }
}
