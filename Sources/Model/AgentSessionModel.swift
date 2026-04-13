import CoreGraphics
import Foundation
import Observation

@MainActor
@Observable
final class AgentSessionModel {
    private static let clientInitializationError = "Model setup failed. Open Settings and verify your provider and API key."
    private static let promptInitializationErrorPrefix = "Prompt configuration failed."
    private static let maxConversationMessages = 24
    private static let maxArchivedTurns = 24
    private static let fullResumeThreshold: TimeInterval = 2 * 60
    private static let resumeContextTurns = 3

    var prompt = ""
    var errorMessage: String?
    var isLoading = false
    var focusRequestToken = UUID()
    var providerName = "Not Configured"
    var modelName = "Unknown Model"
    var lastActivityAt: Date?

    var compactStatusOption: CompactSystemStatusOption = .defaultOption
    var compactSideWidth: CGFloat = CompactNotchLayout.defaultSideWidth
    var compactStatusSymbolName = "clock"
    var compactStatusSymbolVariableValue: Double?
    var compactStatusIsCharging = false
    var compactStatusValueText = "--"
    var compactStatusAccessibilityLabel = "System status"
    var compactShowLeadingLogo = true
    var compactShowStatusIcon = false

    var keyboardTriggerMode: KeyboardTriggerMode = .defaultOption
    var keyboardTriggerTiming: KeyboardTriggerTiming = .defaultOption

    var runState: AgentRunState = .idle
    var runStateDetail = "Idle"
    var currentTurn: ConversationTurn?
    var archivedTurns: [ConversationTurn] = []
    var pendingApproval: AgentPendingApproval?
    var streamingResponsePreview: String?

    private var client: LLMClient?
    private let store: ConversationStore?
    private var promptSet: SystemPromptProvider.PromptSet?
    private var runtimeConfiguration: AgentRuntimeConfiguration = .default
    private let toolRegistry: ToolRegistry
    private var runTask: Task<Void, Never>?
    private var approvalContinuation: CheckedContinuation<Bool, Never>?
    private var compactStatusRefreshTask: Task<Void, Never>?
    private var conversationContext: [ChatCompletionsMessageRequest] = []
    private var currentSessionID: UUID?
    private var lastCollapsedAt: Date?
    private var sessionMemoryMinutes = 7
    private let subprocessSupervisor: SubprocessSupervisor
    let voiceSynthesis: VoiceSynthesisService
    private var voiceSpeakEnabled: Bool = false
    private var voiceSpeakRate: Double = 0.5

    init(
        client: LLMClient? = LLMClient.makeDefault(),
        store: ConversationStore? = ConversationStore.shared,
        subprocessSupervisor: SubprocessSupervisor = SubprocessSupervisor(),
        toolRegistry: ToolRegistry? = nil
    ) {
        self.subprocessSupervisor = subprocessSupervisor
        self.voiceSynthesis = VoiceSynthesisService(
            supervisor: subprocessSupervisor,
            scope: .voicePlayback
        )
        self.client = client
        self.store = store
        self.toolRegistry = toolRegistry ?? DefaultToolRegistryFactory.makeDefaultRegistry(
            subprocessSupervisor: subprocessSupervisor
        )
        self.promptSet = Self.loadPromptSet()

        applyConfiguration(Self.loadConfiguration())
        refreshCompactStatusSnapshot()
        startCompactStatusRefreshLoop()

        var startupErrors: [String] = []
        if client == nil {
            startupErrors.append(Self.clientInitializationError)
        }
        if promptSet == nil {
            startupErrors.append(Self.promptInitializationErrorMessage())
        }
        if !startupErrors.isEmpty {
            errorMessage = startupErrors.joined(separator: "\n")
        }

    }

    var trimmedPrompt: String {
        prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasConfiguredClient: Bool {
        client != nil
    }

    var canSubmitGoal: Bool {
        !trimmedPrompt.isEmpty && !isLoading
    }

    var statusTitle: String {
        if let errorMessage, errorMessage.trimmedNonEmpty != nil {
            return "Issue"
        }

        switch runState {
        case .idle:
            return hasConfiguredClient ? "Ready" : "Offline"
        case .planning:
            return "Planning"
        case .executing:
            return "Running"
        case .waitingApproval:
            return "Approve"
        case .completed:
            return "Done"
        case .failed:
            return "Failed"
        case .cancelled:
            return "Cancelled"
        }
    }

    var statusIconName: String {
        if errorMessage?.trimmedNonEmpty != nil {
            return "exclamationmark.triangle.fill"
        }

        switch runState {
        case .idle:
            return hasConfiguredClient ? "checkmark.circle.fill" : "wifi.slash"
        case .planning:
            return "brain"
        case .executing:
            return "waveform"
        case .waitingApproval:
            return "hand.raised.fill"
        case .completed:
            return "checkmark.seal.fill"
        case .failed:
            return "xmark.octagon.fill"
        case .cancelled:
            return "stop.fill"
        }
    }

    var providerSummary: String {
        "\(providerName) · \(modelName)"
    }

    var topRailLeadingSummary: String {
        "\(statusTitle) · \(modelName)"
    }

    var topRailTrailingSummary: String {
        if let lastActivityAt {
            return lastActivityAt.formatted(date: .omitted, time: .shortened)
        }

        return "No activity"
    }

    var activeGoalSummary: String {
        currentTurn?.goal ?? "No active task"
    }

    var turnMessages: [AgentTurnMessage] {
        guard let current = currentTurnMessage else { return [] }
        return [current]
    }

    var currentTurnTaskID: UUID? {
        currentTurn?.id
    }

    var currentUserTurnText: String? {
        currentTurn?.goal.trimmedNonEmpty
    }

    private var currentTurnMessage: AgentTurnMessage? {
        guard let currentTurn,
              let userText = currentTurn.goal.trimmedNonEmpty else {
            return nil
        }

        let lines = assistantTurnLines
        if lines.isEmpty, !isTurnInProgress, currentTurn.runState == .idle {
            return nil
        }

        return AgentTurnMessage(
            id: currentTurn.id,
            userText: userText,
            assistantLines: lines
        )
    }

    var assistantTurnLines: [AgentTurnLine] {
        let orderedSteps = (currentTurn?.steps ?? []).sorted { $0.index < $1.index }
        var lines: [AgentTurnLine] = []
        var pendingToolCall: AgentStepRecord?
        let waitingApprovalToolName = pendingApproval?.call.name.trimmedNonEmpty

        for step in orderedSteps {
            switch step.kind {
            case .planning:
                continue

            case .reasoning:
                appendLine(
                    AgentTurnLine(
                        id: "step-\(step.index)-reasoning",
                        kind: .reasoning,
                        text: step.detail
                    ),
                    into: &lines
                )

            case .toolCall:
                if let pendingToolCall {
                    appendLine(pendingToolLine(from: pendingToolCall), into: &lines)
                }
                pendingToolCall = step

            case .toolResult:
                let toolName = Self.toolName(
                    from: step.title,
                    fallback: pendingToolCall?.title
                )
                let callDetail = pendingToolCall?.detail.trimmedNonEmpty
                let resultDetail = step.detail.trimmedNonEmpty
                let combinedDetail = Self.combinedToolDetail(
                    toolName: toolName,
                    callDetail: callDetail,
                    resultDetail: resultDetail
                )
                let line = AgentTurnLine(
                    id: "step-\(step.index)-tool-result",
                    kind: .tool(name: toolName, status: step.status),
                    text: combinedDetail
                )
                appendLine(line, into: &lines)
                pendingToolCall = nil

            case .status:
                guard step.status == .failed else {
                    continue
                }

                appendLine(
                    AgentTurnLine(
                        id: "step-\(step.index)-failure",
                        kind: .failure,
                        text: step.detail
                    ),
                    into: &lines
                )

            case .final:
                appendLine(
                    AgentTurnLine(
                        id: "step-\(step.index)-final",
                        kind: .final,
                        text: step.detail
                    ),
                    into: &lines
                )
            }
        }

        if let pendingToolCall {
            let pendingToolName = Self.toolName(from: pendingToolCall.title, fallback: nil)
            let shouldSuppressPendingToolLine =
                runState == .waitingApproval &&
                waitingApprovalToolName == pendingToolName

            if !shouldSuppressPendingToolLine {
                appendLine(pendingToolLine(from: pendingToolCall), into: &lines)
            }
        }

        if isLoading, let preview = streamingResponsePreview?.trimmedNonEmpty {
            appendLine(
                AgentTurnLine(
                    id: "streaming-preview",
                    kind: .reasoning,
                    text: preview
                ),
                into: &lines
            )
        }

        if let finalMessage = currentTurn?.finalMessage?.trimmedNonEmpty,
           shouldAppendTaskFinalMessage(finalMessage, existingLines: lines) {
            appendLine(
                AgentTurnLine(
                    id: "task-final",
                    kind: .final,
                    text: finalMessage
                ),
                into: &lines
            )
        }

        if let failureMessage = currentTurn?.failureMessage?.trimmedNonEmpty,
           shouldAppendTaskFailureMessage(failureMessage, existingLines: lines) {
            appendLine(
                AgentTurnLine(
                    id: "task-failure",
                    kind: .failure,
                    text: failureMessage
                ),
                into: &lines
            )
        }

        if lines.isEmpty, let errorMessage = errorMessage?.trimmedNonEmpty {
            appendLine(
                AgentTurnLine(
                    id: "session-error",
                    kind: .failure,
                    text: errorMessage
                ),
                into: &lines
            )
        }

        return lines
    }

    private static func makeTurnMessage(
        from turn: ConversationTurn,
        pendingApproval: AgentPendingApproval?,
        isLoading: Bool,
        streamingPreview: String?,
        runState: AgentRunState,
        errorMessage: String?
    ) -> AgentTurnMessage? {
        guard let userText = turn.goal.trimmedNonEmpty else { return nil }
        let orderedSteps = turn.steps.sorted { $0.index < $1.index }
        var lines: [AgentTurnLine] = []
        var pendingToolCall: AgentStepRecord?
        let waitingApprovalToolName = pendingApproval?.call.name.trimmedNonEmpty

        for step in orderedSteps {
            switch step.kind {
            case .planning: continue
            case .reasoning:
                Self.appendLineTo(&lines, AgentTurnLine(id: "step-\(step.index)-reasoning", kind: .reasoning, text: step.detail))
            case .toolCall:
                if let pending = pendingToolCall {
                    Self.appendLineTo(&lines, Self.pendingToolLineStatic(from: pending))
                }
                pendingToolCall = step
            case .toolResult:
                let toolName = Self.toolName(from: step.title, fallback: pendingToolCall?.title)
                let combined = Self.combinedToolDetail(toolName: toolName, callDetail: pendingToolCall?.detail.trimmedNonEmpty, resultDetail: step.detail.trimmedNonEmpty)
                Self.appendLineTo(&lines, AgentTurnLine(id: "step-\(step.index)-tool-result", kind: .tool(name: toolName, status: step.status), text: combined))
                pendingToolCall = nil
            case .status:
                guard step.status == .failed else { continue }
                Self.appendLineTo(&lines, AgentTurnLine(id: "step-\(step.index)-failure", kind: .failure, text: step.detail))
            case .final:
                Self.appendLineTo(&lines, AgentTurnLine(id: "step-\(step.index)-final", kind: .final, text: step.detail))
            }
        }

        if let pending = pendingToolCall {
            let pendingToolName = Self.toolName(from: pending.title, fallback: nil)
            let suppress = runState == .waitingApproval && waitingApprovalToolName == pendingToolName
            if !suppress { Self.appendLineTo(&lines, Self.pendingToolLineStatic(from: pending)) }
        }

        if isLoading, let preview = streamingPreview?.trimmedNonEmpty {
            Self.appendLineTo(&lines, AgentTurnLine(id: "streaming-preview", kind: .reasoning, text: preview))
        }

        if let finalMessage = turn.finalMessage?.trimmedNonEmpty,
           Self.shouldAppendTaskFinalMessage(finalMessage, existingLines: lines) {
            Self.appendLineTo(&lines, AgentTurnLine(id: "task-final", kind: .final, text: finalMessage))
        }

        if let failureMessage = turn.failureMessage?.trimmedNonEmpty {
            if !lines.contains(where: { $0.text == failureMessage || $0.text.contains(failureMessage) }) {
                Self.appendLineTo(&lines, AgentTurnLine(id: "task-failure", kind: .failure, text: failureMessage))
            }
        }

        if lines.isEmpty, let error = errorMessage?.trimmedNonEmpty {
            Self.appendLineTo(&lines, AgentTurnLine(id: "session-error", kind: .failure, text: error))
        }

        return AgentTurnMessage(id: turn.id, userText: userText, assistantLines: lines)
    }

    private static func pendingToolLineStatic(from step: AgentStepRecord) -> AgentTurnLine {
        let toolName = Self.toolName(from: step.title, fallback: nil)
        let displayText = step.reason ?? toolName
        return AgentTurnLine(id: "step-\(step.index)-tool-pending", kind: .tool(name: toolName, status: .running), text: displayText)
    }

    private static func appendLineTo(_ lines: inout [AgentTurnLine], _ candidate: AgentTurnLine) {
        guard candidate.text.trimmedNonEmpty != nil else { return }
        lines.append(candidate)
    }

    var activeToolLine: AgentTurnLine? {
        let orderedSteps = (currentTurn?.steps ?? []).sorted { $0.index < $1.index }
        guard let lastToolCall = orderedSteps.last(where: { $0.kind == .toolCall }) else { return nil }
        return pendingToolLine(from: lastToolCall)
    }

    var completedToolCount: Int {
        (currentTurn?.steps ?? []).filter { $0.kind == .toolResult }.count
    }

    var compactRuntimeSymbolName: String {
        switch runState {
        case .idle:
            return compactStatusSymbolName
        case .planning:
            return "brain"
        case .executing:
            if let active = activeToolLine, case .tool(let name, _) = active.kind {
                return ToolIconMapper.symbolName(for: name)
            }
            return "waveform"
        case .waitingApproval:
            return "hand.raised.fill"
        case .completed:
            return "checkmark.seal.fill"
        case .failed:
            return "xmark.octagon.fill"
        case .cancelled:
            return "stop.fill"
        }
    }

    var compactRuntimeValueText: String {
        switch runState {
        case .idle:
            return compactStatusValueText
        case .planning:
            return "Plan"
        case .executing:
            return "Run"
        case .waitingApproval:
            return "Approve"
        case .completed:
            return "Done"
        case .failed:
            return "Fail"
        case .cancelled:
            return "Stop"
        }
    }

    var compactRuntimeAccessibilityLabel: String {
        switch runState {
        case .idle:
            return compactStatusAccessibilityLabel
        case .planning:
            return "Agent is planning"
        case .executing:
            return "Agent is executing"
        case .waitingApproval:
            return "Agent waiting for approval"
        case .completed:
            return "Agent task completed"
        case .failed:
            return "Agent task failed"
        case .cancelled:
            return "Agent task cancelled"
        }
    }

    var isTurnInProgress: Bool {
        runState == .planning || runState == .executing || runState == .waitingApproval
    }

    func requestInputFocus() {
        focusRequestToken = UUID()
    }

    func reloadConfiguration() {
        applyConfiguration(Self.loadConfiguration())
        refreshCompactStatusSnapshot()
        startCompactStatusRefreshLoop()

        promptSet = Self.loadPromptSet()

        client = LLMClient.makeDefault()
        var reloadedErrors: [String] = []
        if client == nil {
            reloadedErrors.append(Self.clientInitializationError)
        }
        if promptSet == nil {
            reloadedErrors.append(Self.promptInitializationErrorMessage())
        }
        if reloadedErrors.isEmpty {
            errorMessage = nil
        } else {
            errorMessage = reloadedErrors.joined(separator: "\n")
        }
    }

    func shutdown() {
        runTask?.cancel()
        runTask = nil
        resolveApprovalContinuation(with: false)
        compactStatusRefreshTask?.cancel()
        compactStatusRefreshTask = nil

        pendingApproval = nil
        streamingResponsePreview = nil
        isLoading = false
        voiceSynthesis.stop()

        Task { [subprocessSupervisor] in
            await subprocessSupervisor.terminateAll(
                policy: .termThenKill(grace: .milliseconds(250))
            )
        }
    }

    func onCollapse(at date: Date = .now) {
        lastCollapsedAt = date
    }

    func resumeOrStartSession(memoryMinutes: Int? = nil, now: Date = .now) {
        resetRuntimeState()
        normalizeCurrentTurnForResume()

        guard let lastCollapsedAt else {
            fullReset()
            return
        }

        let elapsed = now.timeIntervalSince(lastCollapsedAt)
        let effectiveMemoryMinutes = max(1, min(60, memoryMinutes ?? sessionMemoryMinutes))
        let memoryThreshold = TimeInterval(effectiveMemoryMinutes) * 60

        if elapsed < Self.fullResumeThreshold {
            _ = ensureActiveSessionID()
            return
        }

        if elapsed < memoryThreshold {
            trimContext(keepTurns: Self.resumeContextTurns)
            _ = ensureActiveSessionID()
            return
        }

        fullReset()
    }

    private func fullReset() {
        conversationContext = []
        archivedTurns = []
        currentTurn = nil
        currentSessionID = UUID()
        resetRuntimeState()
    }

    private func resetRuntimeState() {
        runState = .idle
        runStateDetail = "Idle"
        isLoading = false
        errorMessage = nil
        streamingResponsePreview = nil
        pendingApproval = nil
        voiceSynthesis.stop()
    }

    func sendPrompt() async {
        await startTaskFromPrompt()
    }

    func startTaskFromPrompt() async {
        let cleanGoal = trimmedPrompt
        guard !cleanGoal.isEmpty else {
            return
        }

        guard let client else {
            errorMessage = Self.clientInitializationError
            return
        }

        guard let promptSet else {
            errorMessage = Self.promptInitializationErrorMessage()
            return
        }

        runTask?.cancel()
        resolveApprovalContinuation(with: false)
        archiveCurrentTurnIfNeeded()

        let turn = ConversationTurn(
            sessionID: ensureActiveSessionID(),
            goal: cleanGoal,
            runState: .planning
        )
        currentTurn = turn
        pendingApproval = nil
        streamingResponsePreview = nil
        runState = .planning
        runStateDetail = "Planning task"
        errorMessage = nil
        isLoading = true
        lastActivityAt = .now
        prompt = ""

        await store?.saveTurn(turn)
        let taskID = turn.id
        let goal = cleanGoal
        let conversationContextSnapshot = Array(conversationContext.suffix(Self.maxConversationMessages))
        let orchestrator = AgentOrchestrator(
            client: client,
            systemPrompt: promptSet.system,
            toolRegistry: toolRegistry,
            configuration: runtimeConfiguration
        )
        runTask = Task { [weak self] in
            guard let self else {
                return
            }

            let outcome = await orchestrator.runTask(
                taskID: taskID,
                goal: goal,
                conversationContext: conversationContextSnapshot,
                onEvent: { event in
                    await MainActor.run {
                        self.consume(event: event, taskID: taskID)
                    }
                },
                requestApproval: { approval in
                    await MainActor.run {
                        self.pendingApproval = approval
                        self.runState = .waitingApproval
                        self.runStateDetail = "Awaiting confirmation for \(approval.call.name)"
                        self.isLoading = false
                        self.lastActivityAt = .now
                    }

                    let approved = await self.waitForApprovalDecision()

                    return approved
                }
            )

            await MainActor.run {
                self.finishTask(taskID: taskID, userGoal: goal, outcome: outcome)
            }
        }
    }

    func cancelTaskRun() {
        runTask?.cancel()
        runTask = nil
        resolveApprovalContinuation(with: false)

        pendingApproval = nil
        streamingResponsePreview = nil
        isLoading = false
        runState = .cancelled
        runStateDetail = "Cancelled"
        lastActivityAt = .now

        if var currentTurn {
            currentTurn.runState = .cancelled
            currentTurn.failureMessage = "Task cancelled"
            currentTurn.completedAt = .now
            self.currentTurn = currentTurn

            Task {
                await self.store?.saveTurn(currentTurn)
            }
        }
    }

    func resumeTaskRun() {
        guard let currentTurn else { return }
        guard runState == .failed || runState == .cancelled else { return }
        prompt = currentTurn.goal
        Task { await startTaskFromPrompt() }
    }

    func retryTaskRun() {
        guard let currentTurn else { return }
        prompt = currentTurn.goal
        Task { await startTaskFromPrompt() }
    }

    func approvePendingAction() {
        guard pendingApproval != nil else {
            return
        }

        pendingApproval = nil
        streamingResponsePreview = nil
        isLoading = true
        runState = .executing
        runStateDetail = "Approval granted"
        lastActivityAt = .now
        resolveApprovalContinuation(with: true)
    }

    func rejectPendingAction() {
        guard pendingApproval != nil else {
            return
        }

        pendingApproval = nil
        isLoading = false
        runState = .failed
        runStateDetail = "Approval rejected"
        lastActivityAt = .now
        resolveApprovalContinuation(with: false)
    }

    private func consume(event: AgentOrchestratorEvent, taskID: UUID) {
        switch event {
        case .stateChanged(let state, let detail):
            runState = state
            runStateDetail = detail
            isLoading = state == .planning || state == .executing
            lastActivityAt = .now

        case .streamingDelta(let delta):
            streamingResponsePreview = (streamingResponsePreview ?? "") + delta
            lastActivityAt = .now
            if voiceSpeakEnabled {
                voiceSynthesis.appendStreamingText(delta, rate: Float(voiceSpeakRate))
            }

        case .step(let step):
            streamingResponsePreview = nil
            currentTurn?.steps.append(step)
            lastActivityAt = .now

        case .approvalRequested(let approval):
            pendingApproval = approval
            runState = .waitingApproval
            runStateDetail = "Waiting for approval"
            isLoading = false
            lastActivityAt = .now

        case .approvalResolved:
            lastActivityAt = .now

        case .toolInvocation:
            break

        case .completed(let message):
            if var currentTurn {
                currentTurn.runState = .completed
                currentTurn.finalMessage = message
                currentTurn.failureMessage = nil
                currentTurn.completedAt = .now
                self.currentTurn = currentTurn
            }
            runState = .completed
            runStateDetail = "Completed"
            isLoading = false
            errorMessage = nil
            pendingApproval = nil
            streamingResponsePreview = nil
            lastActivityAt = .now
            if voiceSpeakEnabled {
                voiceSynthesis.flushStreamingText(rate: Float(voiceSpeakRate))
            }

        case .failed(let message):
            if var currentTurn {
                currentTurn.runState = .failed
                currentTurn.failureMessage = message
                currentTurn.completedAt = .now
                self.currentTurn = currentTurn
            }
            runState = .failed
            runStateDetail = "Failed"
            errorMessage = message
            isLoading = false
            pendingApproval = nil
            streamingResponsePreview = nil
            lastActivityAt = .now
        }
    }

    private func finishTask(taskID: UUID, userGoal: String, outcome: AgentRunOutcome) {
        if runState == .cancelled, currentTurn?.id == taskID {
            return
        }

        let alreadySettledByEvent =
            currentTurn?.id == taskID &&
            runState == outcome.state &&
            currentTurn?.finalMessage == outcome.finalMessage &&
            currentTurn?.failureMessage == outcome.errorMessage

        if var currentTurn, currentTurn.id == taskID, !alreadySettledByEvent {
            currentTurn.runState = outcome.state
            currentTurn.finalMessage = outcome.finalMessage
            currentTurn.failureMessage = outcome.errorMessage
            currentTurn.completedAt = .now
            self.currentTurn = currentTurn
        }

        runTask = nil
        errorMessage = outcome.state == .failed ? outcome.errorMessage : nil
        runState = outcome.state
        isLoading = false
        pendingApproval = nil
        if outcome.state == .completed || outcome.state == .failed || outcome.state == .cancelled {
            streamingResponsePreview = nil
        }
        lastActivityAt = .now

        // Update context and persist the completed turn
        if let userText = userGoal.trimmedNonEmpty,
           let assistantText = outcome.finalMessage?.trimmedNonEmpty ?? outcome.errorMessage?.trimmedNonEmpty {
            conversationContext.append(ChatCompletionsMessageRequest(role: "user", content: userText))
            conversationContext.append(ChatCompletionsMessageRequest(role: "assistant", content: assistantText))
            conversationContext = Array(conversationContext.suffix(Self.maxConversationMessages))
        }

        if let completedTurn = currentTurn, completedTurn.id == taskID {
            Task { await self.store?.saveTurn(completedTurn) }
        }
    }

    private func waitForApprovalDecision() async -> Bool {
        await withCheckedContinuation { continuation in
            approvalContinuation = continuation
        }
    }

    private func resolveApprovalContinuation(with approved: Bool) {
        guard let approvalContinuation else {
            return
        }

        self.approvalContinuation = nil
        approvalContinuation.resume(returning: approved)
    }

    private func archiveCurrentTurnIfNeeded() {
        guard let currentTurn,
              currentTurn.goal.trimmedNonEmpty != nil else {
            return
        }

        let hasContent = !currentTurn.steps.isEmpty || currentTurn.runState != .idle
        guard hasContent else { return }

        archivedTurns.removeAll { $0.id == currentTurn.id }
        archivedTurns.append(currentTurn)
        if archivedTurns.count > Self.maxArchivedTurns {
            archivedTurns = Array(archivedTurns.suffix(Self.maxArchivedTurns))
        }
    }

    private func normalizeCurrentTurnForResume() {
        guard let currentTurn else {
            return
        }

        if Self.isTurnCompleted(currentTurn) {
            archiveCurrentTurnIfNeeded()
        }

        self.currentTurn = nil
    }

    private func trimContext(keepTurns: Int) {
        guard keepTurns > 0 else {
            fullReset()
            return
        }

        let recentTurns = Array(archivedTurns.suffix(keepTurns))
        guard !recentTurns.isEmpty else {
            fullReset()
            return
        }

        let completeTurns = recentTurns.filter(Self.turnHasCompleteContext)
        let rebuiltContext = Self.makeConversationContext(from: completeTurns)

        guard !completeTurns.isEmpty, !rebuiltContext.isEmpty else {
            fullReset()
            return
        }

        archivedTurns = completeTurns
        conversationContext = Array(rebuiltContext.suffix(Self.maxConversationMessages))
        currentSessionID = completeTurns.last?.sessionID
    }

    private static func turnHasCompleteContext(_ turn: ConversationTurn) -> Bool {
        turn.goal.trimmedNonEmpty != nil &&
            (turn.finalMessage?.trimmedNonEmpty ?? turn.failureMessage?.trimmedNonEmpty) != nil
    }

    private static func makeConversationContext(from turns: [ConversationTurn]) -> [ChatCompletionsMessageRequest] {
        var messages: [ChatCompletionsMessageRequest] = []
        for turn in turns {
            guard let userText = turn.goal.trimmedNonEmpty,
                  let assistantText = turn.finalMessage?.trimmedNonEmpty ?? turn.failureMessage?.trimmedNonEmpty else {
                continue
            }

            messages.append(ChatCompletionsMessageRequest(role: "user", content: userText))
            messages.append(ChatCompletionsMessageRequest(role: "assistant", content: assistantText))
        }

        return messages
    }

    private static func isTurnCompleted(_ turn: ConversationTurn) -> Bool {
        switch turn.runState {
        case .completed, .failed, .cancelled:
            return true
        case .idle, .planning, .executing, .waitingApproval:
            return false
        }
    }

    @discardableResult
    private func ensureActiveSessionID() -> UUID {
        if let currentSessionID {
            return currentSessionID
        }

        if let archivedSessionID = archivedTurns.last?.sessionID {
            currentSessionID = archivedSessionID
            return archivedSessionID
        }

        let newSessionID = UUID()
        currentSessionID = newSessionID
        return newSessionID
    }

    private func pendingToolLine(from step: AgentStepRecord) -> AgentTurnLine {
        let toolName = Self.toolName(from: step.title, fallback: nil)
        let displayText = step.reason ?? toolName
        return AgentTurnLine(id: "step-\(step.index)-tool-pending", kind: .tool(name: toolName, status: .running), text: displayText)
    }

    private func appendLine(_ candidate: AgentTurnLine, into lines: inout [AgentTurnLine]) {
        guard candidate.text.trimmedNonEmpty != nil else {
            return
        }

        lines.append(candidate)
    }

    private func shouldAppendTaskFailureMessage(_ failureMessage: String, existingLines: [AgentTurnLine]) -> Bool {
        guard failureMessage.trimmedNonEmpty != nil else {
            return false
        }

        if existingLines.contains(where: { line in
            line.text == failureMessage || line.text.contains(failureMessage)
        }) {
            return false
        }

        return true
    }

    private func shouldAppendTaskFinalMessage(_ finalMessage: String, existingLines: [AgentTurnLine]) -> Bool {
        Self.shouldAppendTaskFinalMessage(finalMessage, existingLines: existingLines)
    }

    private static func shouldAppendTaskFinalMessage(_ finalMessage: String, existingLines: [AgentTurnLine]) -> Bool {
        guard finalMessage.trimmedNonEmpty != nil else {
            return false
        }

        if existingLines.contains(where: { line in
            if case .final = line.kind {
                return line.text == finalMessage
            }
            return false
        }) {
            return false
        }

        return true
    }

    private static func toolName(from title: String, fallback: String?) -> String {
        for prefix in ["Call tool: ", "Tool result: ", "Tool failed: "] {
            if let value = stripPrefix(prefix, from: title)?.trimmedNonEmpty {
                return value
            }
        }

        if let fallback {
            for prefix in ["Call tool: ", "Tool result: ", "Tool failed: "] {
                if let value = stripPrefix(prefix, from: fallback)?.trimmedNonEmpty {
                    return value
                }
            }
        }

        return "tool"
    }

    private static func stripPrefix(_ prefix: String, from source: String) -> String? {
        guard source.hasPrefix(prefix) else {
            return nil
        }

        return String(source.dropFirst(prefix.count))
    }

    private static func combinedToolDetail(
        toolName: String,
        callDetail: String?,
        resultDetail: String?
    ) -> String {
        toolName
    }

    private static func loadConfiguration(
        configurationStore: SQLiteConfigurationStore = .init()
    ) -> MossConfiguration? {
        try? configurationStore.loadOrCreate()
    }

    private static func loadPromptSet() -> SystemPromptProvider.PromptSet? {
        try? SystemPromptProvider.loadPromptSet()
    }

    private static func promptInitializationErrorMessage() -> String {
        let reason: String
        do {
            _ = try SystemPromptProvider.loadPromptSet()
            reason = "Unknown prompt loading issue."
        } catch let promptLoadError as SystemPromptProvider.PromptLoadError {
            switch promptLoadError {
            case .missingFile:
                reason = "Required prompt resources are missing."
            case .unreadableFile:
                reason = "A prompt resource could not be read."
            case .emptyFile:
                reason = "A prompt resource is empty."
            }
        } catch {
            reason = "Required prompt resources could not be loaded."
        }

        return "\(promptInitializationErrorPrefix) \(reason)"
    }

    private func applyConfiguration(_ configuration: MossConfiguration?) {
        if let provider = configuration?.currentProvider {
            providerName = provider.name
            modelName = provider.modelID
        } else {
            providerName = "Not Configured"
            modelName = "Unknown Model"
        }

        compactStatusOption = configuration?.compactStatus ?? .defaultOption
        compactSideWidth = CompactNotchLayout.clampedSideWidth(
            CGFloat(configuration?.compactSideWidth ?? Double(CompactNotchLayout.defaultSideWidth))
        )
        compactShowLeadingLogo = configuration?.compactShowLeadingLogo ?? true
        compactShowStatusIcon = configuration?.compactShowStatusIcon ?? false
        keyboardTriggerMode = configuration?.keyboardTriggerMode ?? .defaultOption
        keyboardTriggerTiming = configuration?.keyboardTriggerTiming ?? .defaultOption
        runtimeConfiguration = configuration?.agentRuntimeConfiguration ?? .default
        voiceSpeakEnabled = configuration?.voiceSpeakEnabled ?? false
        voiceSpeakRate = configuration?.voiceSpeakRate ?? 0.5
        sessionMemoryMinutes = max(1, min(60, configuration?.sessionMemoryMinutes ?? 7))
    }

    private func refreshCompactStatusSnapshot(now: Date = .now) {
        let snapshot = CompactSystemStatusProvider.snapshot(for: compactStatusOption, now: now)
        compactStatusSymbolName = snapshot.symbolName
        compactStatusSymbolVariableValue = snapshot.symbolVariableValue
        compactStatusIsCharging = snapshot.isCharging
        compactStatusValueText = snapshot.valueText
        compactStatusAccessibilityLabel = snapshot.accessibilityLabel
    }

    private func startCompactStatusRefreshLoop() {
        compactStatusRefreshTask?.cancel()
        compactStatusRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else {
                    return
                }

                await MainActor.run {
                    self.refreshCompactStatusSnapshot()
                }

                let interval = await MainActor.run {
                    self.compactStatusOption.refreshInterval
                }
                try? await Task.sleep(for: interval)
            }
        }
    }
}
