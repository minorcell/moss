import AppKit
import DynamicNotchKit
import Foundation

@MainActor
final class NotchController {
    private enum CompactOrigin {
        case userInitiated
        case systemWorking
    }

    private let sessionModel: AgentSessionModel
    private var interactionMonitor: NotchInteractionMonitor?
    private var functionKeyDetector: FunctionKeyLongPressDetector?
    private var presentationState: NotchPresentationState = .hidden
    private var compactOrigin: CompactOrigin = .userInitiated
    private var modelObservationTask: Task<Void, Never>?

    private lazy var notch: DynamicNotch<ExpandedNotchView, CompactLeadingView, CompactTrailingView> = {
        let dynamicNotch = DynamicNotch(
            hoverBehavior: [.keepVisible, .increaseShadow],
            style: .auto
        ) {
            ExpandedNotchView(
                model: self.sessionModel,
                onSend: { [weak self] in self?.handleSend() }
            )
        } compactLeading: {
            CompactLeadingView(
                model: self.sessionModel,
                onExpand: { [weak self] in self?.handleExpandAndFocus() }
            )
        } compactTrailing: {
            CompactTrailingView(
                model: self.sessionModel,
                onExpand: { [weak self] in self?.handleExpandAndFocus() }
            )
        }

        dynamicNotch.transitionConfiguration = DynamicNotchTransitionConfiguration(
            openingAnimation: .bouncy(duration: 0.4),
            closingAnimation: .smooth(duration: 0.4),
            conversionAnimation: .bouncy(duration: 0.4),
            skipIntermediateHides: true
        )

        return dynamicNotch
    }()

    init(sessionModel: AgentSessionModel = AgentSessionModel()) {
        self.sessionModel = sessionModel
    }

    func start() {
        installEventMonitors()
        startObservingModel()

        Task {
            await showCompact()
        }
    }

    func stop() {
        modelObservationTask?.cancel()
        modelObservationTask = nil

        interactionMonitor?.stop()
        interactionMonitor = nil

        functionKeyDetector?.stop()
        functionKeyDetector = nil

        Task {
            await notch.hide()
            presentationState = .hidden
        }
    }

    func expandFromStatusItem() {
        handleExpandAndFocus()
    }

    func reloadConfiguration() {
        installKeyboardTriggerMonitor()
    }

    private func installEventMonitors() {
        interactionMonitor = NotchInteractionMonitor(
            windowProvider: { [weak self] in
                self?.notch.windowController?.window
            },
            isExpandedProvider: { [weak self] in
                self?.presentationState == .expanded
            },
            shouldPreventAutoCollapse: { [weak self] in
                guard let self else { return false }
                return self.sessionModel.pendingApproval != nil
                    || self.sessionModel.runState == .planning
            },
            onCollapseRequest: { [weak self] in
                self?.handleCollapse()
            },
            onEscape: { [weak self] in
                self?.handleEscape()
            }
        )
        interactionMonitor?.start()

        installKeyboardTriggerMonitor()
    }

    private func installKeyboardTriggerMonitor() {
        functionKeyDetector?.stop()
        functionKeyDetector = nil

        guard sessionModel.keyboardTriggerMode != .disabled else {
            return
        }

        functionKeyDetector = FunctionKeyLongPressDetector(
            triggerMode: sessionModel.keyboardTriggerMode,
            triggerDuration: sessionModel.keyboardTriggerTiming.triggerDuration,
            onLongPress: { [weak self] in
                self?.handleExpandAndFocus()
            }
        )
        functionKeyDetector?.start()
    }

    private func handleExpandAndFocus() {
        Task {
            await expandAndFocus()
        }
    }

    private func handleCollapse() {
        let origin: CompactOrigin = sessionModel.runState == .executing ? .systemWorking : .userInitiated
        Task {
            await showCompact(origin: origin)
        }
    }

    private func handleEscape() {
        Task {
            await showCompact(origin: .userInitiated)
        }
    }

    private func handleSend() {
        Task {
            await sessionModel.sendPrompt()
        }
    }

    private func startObservingModel() {
        modelObservationTask?.cancel()
        modelObservationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            self.observeRunState(previous: self.sessionModel.runState)
            self.observePendingApproval(hadApproval: self.sessionModel.pendingApproval != nil)
        }
    }

    private func observeRunState(previous: AgentRunState) {
        withObservationTracking {
            _ = sessionModel.runState
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let new = self.sessionModel.runState
                self.handleRunStateChange(previous: previous, new: new)
                self.observeRunState(previous: new)
            }
        }
    }

    private func observePendingApproval(hadApproval: Bool) {
        withObservationTracking {
            _ = sessionModel.pendingApproval
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let hasApproval = self.sessionModel.pendingApproval != nil
                if !hadApproval, hasApproval, self.presentationState == .compact {
                    self.handleExpandAndFocus()
                }
                self.observePendingApproval(hadApproval: hasApproval)
            }
        }
    }

    private func handleRunStateChange(previous: AgentRunState, new: AgentRunState) {
        if previous != .executing, new == .executing {
            interactionMonitor?.evaluateAutoCollapse()
        }

        if new == .failed, presentationState == .compact, compactOrigin == .systemWorking {
            handleExpandAndFocus()
        }
    }

    private func expandAndFocus() async {
        if presentationState != .expanded {
            sessionModel.resumeOrStartSession()
            await notch.expand()
            presentationState = .expanded
        }

        applyDarkAppearanceToNotchWindow()
        NSApp.activate(ignoringOtherApps: true)
        notch.windowController?.window?.makeKeyAndOrderFront(nil)
        sessionModel.requestInputFocus()
    }

    private func showCompact(origin: CompactOrigin = .userInitiated) async {
        guard presentationState != .compact else { return }
        if presentationState == .expanded {
            sessionModel.onCollapse()
        }

        await notch.compact()
        presentationState = .compact
        compactOrigin = origin
        applyDarkAppearanceToNotchWindow()
    }

    private func applyDarkAppearanceToNotchWindow() {
        notch.windowController?.window?.appearance = NSAppearance(named: .darkAqua)
    }
}
