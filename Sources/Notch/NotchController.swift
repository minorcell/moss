import AppKit
import DynamicNotchKit
import Foundation

@MainActor
final class NotchController {
    private let sessionModel: AgentSessionModel
    private var interactionMonitor: NotchInteractionMonitor?
    private var functionKeyDetector: FunctionKeyLongPressDetector?
    private var presentationState: NotchPresentationState = .hidden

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

        Task {
            await showCompact()
        }
    }

    func stop() {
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
                (self?.sessionModel.isLoading ?? false) || self?.sessionModel.pendingApproval != nil
            },
            onCollapseRequest: { [weak self] in
                self?.handleCollapse()
            },
            onEscape: { [weak self] in
                self?.handleCollapse()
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
        Task {
            await showCompact()
        }
    }

    private func handleSend() {
        Task {
            await sessionModel.sendPrompt()
            interactionMonitor?.evaluateAutoCollapse()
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

    private func showCompact() async {
        guard presentationState != .compact else { return }
        if presentationState == .expanded {
            sessionModel.onCollapse()
        }

        await notch.compact()
        presentationState = .compact
        applyDarkAppearanceToNotchWindow()
    }

    private func applyDarkAppearanceToNotchWindow() {
        notch.windowController?.window?.appearance = NSAppearance(named: .darkAqua)
    }
}
