import Foundation

actor AgentOrchestrator {
    typealias EventSink = @Sendable (AgentOrchestratorEvent) async -> Void
    typealias ApprovalRequester = @Sendable (AgentPendingApproval) async -> Bool

    private let client: any AgentStepCompleting
    private let systemPrompt: String
    private let toolRegistry: ToolRegistry
    private let configuration: AgentRuntimeConfiguration

    init(
        client: any AgentStepCompleting,
        systemPrompt: String,
        toolRegistry: ToolRegistry,
        configuration: AgentRuntimeConfiguration
    ) {
        self.client = client
        self.systemPrompt = systemPrompt
        self.toolRegistry = toolRegistry
        self.configuration = configuration
    }

    func runTask(
        taskID: UUID,
        goal: String,
        conversationContext: [ChatCompletionsMessageRequest],
        onEvent: @escaping EventSink,
        requestApproval: ApprovalRequester
    ) async -> AgentRunOutcome {
        var stateMachine = AgentStateMachine()
        let approvalGuard = AgentApprovalGuard(policy: configuration.approvalPolicy)
        var collectedSteps: [AgentStepRecord] = []
        var nextStepIndex = 1
        let toolDefinitions = Self.injectReasonField(into: await toolRegistry.allDefinitions())
        var messageHistory = makeInitialMessageHistory(
            goal: goal,
            conversationContext: conversationContext
        )

        var iteration = 0
        while true {
            iteration += 1
            guard !Task.isCancelled else {
                _ = stateMachine.transition(to: .cancelled)
                await onEvent(.stateChanged(.cancelled, detail: "Task cancelled"))
                return AgentRunOutcome(state: .cancelled, finalMessage: nil, errorMessage: "Task cancelled")
            }

            _ = stateMachine.transition(to: .planning)
            await onEvent(.stateChanged(.planning, detail: "Planning step \(iteration)"))

            let planningStep = AgentStepRecord(
                index: nextStepIndex,
                kind: .planning,
                status: .completed,
                title: "Planning",
                detail: "Analyzing objective and choosing next action."
            )
            nextStepIndex += 1
            collectedSteps.append(planningStep)
            await onEvent(.step(planningStep))

            do {
                let messagesSnapshot = messageHistory
                let completion = try await runWithTimeout(seconds: configuration.clampedStepTimeoutSeconds) {
                    try await self.client.streamAgentStep(
                        messages: messagesSnapshot,
                        tools: toolDefinitions,
                        onDelta: { delta in
                            await onEvent(.streamingDelta(delta))
                        }
                    )
                }

                let assistantText = completion.assistantText?.trimmedNonEmpty
                let toolCalls = completion.toolCalls

                if let assistantText, !toolCalls.isEmpty {
                    let reasoningStep = AgentStepRecord(
                        index: nextStepIndex,
                        kind: .reasoning,
                        status: .completed,
                        title: "Reasoning",
                        detail: assistantText
                    )
                    nextStepIndex += 1
                    collectedSteps.append(reasoningStep)
                    await onEvent(.step(reasoningStep))
                }

                let assistantMessage = ChatCompletionsMessageRequest(
                    role: "assistant",
                    content: assistantText,
                    toolCalls: toolCalls.map { call in
                        ChatCompletionsToolCallRequest(
                            id: call.id,
                            name: call.name,
                            argumentsJSON: call.argumentsJSON
                        )
                    }
                )
                messageHistory.append(assistantMessage)

                if toolCalls.isEmpty {
                    guard let finalMessage = assistantText else {
                        let message = "Model returned no text and no tool calls."
                        _ = stateMachine.transition(to: .failed)
                        let failStep = AgentStepRecord(
                            index: nextStepIndex,
                            kind: .status,
                            status: .failed,
                            title: "Task failed",
                            detail: message
                        )
                        await onEvent(.step(failStep))
                        await onEvent(.stateChanged(.failed, detail: "Empty response"))
                        await onEvent(.failed(message: message))
                        return AgentRunOutcome(state: .failed, finalMessage: nil, errorMessage: message)
                    }

                    _ = stateMachine.transition(to: .completed)
                    let finalStep = AgentStepRecord(
                        index: nextStepIndex,
                        kind: .final,
                        status: .completed,
                        title: "Task completed",
                        detail: finalMessage
                    )
                    await onEvent(.step(finalStep))
                    await onEvent(.stateChanged(.completed, detail: "Completed"))
                    await onEvent(.completed(message: finalMessage))
                    return AgentRunOutcome(state: .completed, finalMessage: finalMessage, errorMessage: nil)
                }

                for call in toolCalls {
                    let effectLevel = await toolRegistry.sideEffectLevel(for: call.name) ?? .externalAction

                    let callStep = AgentStepRecord(
                        index: nextStepIndex,
                        kind: .toolCall,
                        status: .completed,
                        title: "Call tool: \(call.name)",
                        detail: call.argumentsSummary,
                        reason: call.arguments["_reason"]
                    )
                    nextStepIndex += 1
                    collectedSteps.append(callStep)
                    await onEvent(.step(callStep))

                    if approvalGuard.requiresApproval(for: effectLevel) {
                        _ = stateMachine.transition(to: .waitingApproval)
                        await onEvent(.stateChanged(.waitingApproval, detail: "Waiting for approval"))

                        let approvalSummary = assistantText ?? "This action may modify system data."
                        let approval = AgentPendingApproval(
                            taskID: taskID,
                            call: call,
                            sideEffectLevel: effectLevel,
                            summary: approvalSummary
                        )
                        await onEvent(.approvalRequested(approval))

                        let approved = await requestApproval(approval)
                        await onEvent(.approvalResolved(approvalID: approval.id, approved: approved))

                        if !approved {
                            let rejectionMessage = "User rejected tool call: \(call.name)"
                            let rejectedStep = AgentStepRecord(
                                index: nextStepIndex,
                                kind: .toolResult,
                                status: .failed,
                                title: "Tool result: \(call.name)",
                                detail: rejectionMessage
                            )
                            nextStepIndex += 1
                            collectedSteps.append(rejectedStep)
                            await onEvent(.step(rejectedStep))
                            messageHistory.append(
                                ChatCompletionsMessageRequest(
                                    role: "tool",
                                    content: rejectionMessage,
                                    name: call.name,
                                    toolCallID: call.id
                                )
                            )
                            continue
                        }
                    }

                    _ = stateMachine.transition(to: .executing)
                    await onEvent(.stateChanged(.executing, detail: "Executing \(call.name)"))

                    let startedAt = Date.now

                    do {
                        let result = try await runWithTimeout(seconds: configuration.clampedStepTimeoutSeconds) {
                            try await self.toolRegistry.execute(call: call)
                        }

                        let latencyMS = Int(Date.now.timeIntervalSince(startedAt) * 1_000)
                        let detail = result.summary.trimmedNonEmpty ?? "Tool finished in \(latencyMS)ms."
                        await onEvent(
                            .toolInvocation(
                                call: call,
                                sideEffectLevel: effectLevel,
                                success: true,
                                resultText: result.rawOutput.trimmedNonEmpty ?? result.summary,
                                errorText: nil,
                                latencyMS: latencyMS
                            )
                        )

                        let resultStep = AgentStepRecord(
                            index: nextStepIndex,
                            kind: .toolResult,
                            status: .completed,
                            title: "Tool result: \(call.name)",
                            detail: detail
                        )
                        nextStepIndex += 1
                        collectedSteps.append(resultStep)
                        await onEvent(.step(resultStep))

                        messageHistory.append(
                            ChatCompletionsMessageRequest(
                                role: "tool",
                                content: result.rawOutput.trimmedNonEmpty ?? result.summary,
                                name: call.name,
                                toolCallID: call.id
                            )
                        )
                    } catch {
                        let guidance = "Tool \(call.name) failed: \(error.localizedDescription)"
                        let latencyMS = Int(Date.now.timeIntervalSince(startedAt) * 1_000)

                        await onEvent(
                            .toolInvocation(
                                call: call,
                                sideEffectLevel: effectLevel,
                                success: false,
                                resultText: nil,
                                errorText: guidance,
                                latencyMS: latencyMS
                            )
                        )

                        let failedStep = AgentStepRecord(
                            index: nextStepIndex,
                            kind: .toolResult,
                            status: .failed,
                            title: "Tool result: \(call.name)",
                            detail: guidance
                        )
                        nextStepIndex += 1
                        collectedSteps.append(failedStep)
                        await onEvent(.step(failedStep))

                        messageHistory.append(
                            ChatCompletionsMessageRequest(
                                role: "tool",
                                content: guidance,
                                name: call.name,
                                toolCallID: call.id
                            )
                        )
                    }
                }
            } catch {
                let message = "Agent loop error: \(error.localizedDescription)"
                let step = AgentStepRecord(
                    index: nextStepIndex,
                    kind: .status,
                    status: .failed,
                    title: "Planning failed",
                    detail: message
                )
                await onEvent(.step(step))
                await onEvent(.failed(message: message))
                return AgentRunOutcome(state: .failed, finalMessage: nil, errorMessage: message)
            }
        }

    }

    private func runWithTimeout<T: Sendable>(
        seconds: Int,
        operation: @Sendable @escaping () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }

            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                throw AgentOrchestratorError.timeout(seconds)
            }

            guard let firstResult = try await group.next() else {
                throw AgentOrchestratorError.noResult
            }

            group.cancelAll()
            return firstResult
        }
    }

    private func makeInitialMessageHistory(
        goal: String,
        conversationContext: [ChatCompletionsMessageRequest]
    ) -> [ChatCompletionsMessageRequest] {
        var messages: [ChatCompletionsMessageRequest] = []
        messages.append(
            ChatCompletionsMessageRequest(
                role: "system",
                content: systemPrompt
            )
        )

        messages.append(
            ChatCompletionsMessageRequest(
                role: "system",
                content: "Current date and time: \(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day().year().hour().minute().timeZone()))"
            )
        )

        if !conversationContext.isEmpty {
            messages.append(contentsOf: conversationContext)
        }

        messages.append(
            ChatCompletionsMessageRequest(
                role: "user",
                content: goal
            )
        )
        return messages
    }

}

extension AgentOrchestrator {
    private static func injectReasonField(into definitions: [AgentToolDefinition]) -> [AgentToolDefinition] {
        let reasonField = JSONValue.object([
            "type": .string("string"),
            "description": .string("A brief, user-facing label for this action in 8 characters or fewer. Match the user's language (Chinese if user writes in Chinese)."),
        ])
        return definitions.map { definition in
            guard case .object(var schema) = definition.inputSchema,
                  case .object(var props) = schema["properties"] else {
                return definition
            }
            props["_reason"] = reasonField
            schema["properties"] = .object(props)
            return AgentToolDefinition(
                name: definition.name,
                summary: definition.summary,
                sideEffectLevel: definition.sideEffectLevel,
                inputSchema: .object(schema)
            )
        }
    }
}

enum AgentOrchestratorError: LocalizedError {
    case timeout(Int)
    case noResult

    var errorDescription: String? {
        switch self {
        case .timeout(let seconds):
            return "Timed out after \(seconds) seconds"
        case .noResult:
            return "No result returned"
        }
    }
}
