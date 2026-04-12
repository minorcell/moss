import XCTest
@testable import moss

final class AgentOrchestratorIntegrationTests: XCTestCase {
    func testOrchestratorConvergesWithToolAndFinalResponse() async {
        let client = FakeLLMClient(
            completions: [
                AgentLLMCompletion(
                    assistantText: "让我看看你今天的安排。",
                    toolCalls: [
                        AgentToolCall(
                            id: "call-1",
                            name: "list_today_schedule",
                            arguments: [:]
                        ),
                    ]
                ),
                AgentLLMCompletion(
                    assistantText: "Today you have a standup at 10:00.",
                    toolCalls: []
                ),
            ]
        )

        let registry = ToolRegistry(
            tools: [
                FakeTool(
                    definition: AgentToolDefinition(
                        name: "list_today_schedule",
                        summary: "Read today's schedule",
                        sideEffectLevel: .readOnly,
                        inputSchema: .object([
                            "type": .string("object"),
                            "properties": .object([:]),
                        ])
                    ),
                    output: "standup 10:00"
                ),
            ]
        )

        let orchestrator = AgentOrchestrator(
            client: client,
            systemPrompt: "You are Moss.",
            toolRegistry: registry,
            configuration: .default
        )

        let probe = EventProbe()

        let outcome = await orchestrator.runTask(
            taskID: UUID(),
            goal: "What's on my schedule today?",
            conversationContext: [],
            onEvent: { event in
                switch event {
                case .stateChanged(let state, _):
                    await probe.recordState(state)
                case .toolInvocation(_, _, let success, _, _, _):
                    if success {
                        await probe.markSuccessfulInvocation()
                    }
                default:
                    break
                }
            },
            requestApproval: { _ in
                XCTFail("Read-only tool should not require approval")
                return false
            }
        )

        XCTAssertEqual(outcome.state, .completed)
        XCTAssertEqual(outcome.finalMessage, "Today you have a standup at 10:00.")

        let recordedStates = await probe.recordedStates()
        let hasSuccessfulInvocation = await probe.hasSuccessfulInvocation()
        XCTAssertTrue(recordedStates.contains(.planning))
        XCTAssertTrue(recordedStates.contains(.executing))
        XCTAssertTrue(recordedStates.contains(.completed))
        XCTAssertTrue(hasSuccessfulInvocation)
    }

    func testOrchestratorDoesNotFailWhenApprovalRejected() async {
        let client = FakeLLMClient(
            completions: [
                AgentLLMCompletion(
                    assistantText: "我准备创建提醒。",
                    toolCalls: [
                        AgentToolCall(
                            id: "call-reminder",
                            name: "create_reminder",
                            arguments: [
                                "title": "Submit weekly report",
                                "due": "tomorrow 9am",
                            ]
                        ),
                    ]
                ),
                AgentLLMCompletion(
                    assistantText: "已跳过创建提醒。要我改成日历事件吗？",
                    toolCalls: []
                ),
            ]
        )

        let registry = ToolRegistry(
            tools: [
                FakeTool(
                    definition: AgentToolDefinition(
                        name: "create_reminder",
                        summary: "Create reminder",
                        sideEffectLevel: .localWrite,
                        inputSchema: .object([
                            "type": .string("object"),
                            "properties": .object([
                                "title": .object(["type": .string("string")]),
                                "due": .object(["type": .string("string")]),
                            ]),
                            "required": .array([.string("title"), .string("due")]),
                        ])
                    ),
                    output: "Reminder created"
                ),
            ]
        )

        let orchestrator = AgentOrchestrator(
            client: client,
            systemPrompt: "You are Moss.",
            toolRegistry: registry,
            configuration: AgentRuntimeConfiguration(
                maxSteps: 6,
                stepTimeoutSeconds: 40,
                approvalPolicy: .requireForAnySideEffect
            )
        )

        let probe = EventProbe()

        let outcome = await orchestrator.runTask(
            taskID: UUID(),
            goal: "Remind me tomorrow",
            conversationContext: [],
            onEvent: { event in
                if case .approvalRequested = event {
                    await probe.markApprovalRequested()
                }
            },
            requestApproval: { _ in
                false
            }
        )

        let didRequestApproval = await probe.didRequestApproval()
        XCTAssertTrue(didRequestApproval)
        XCTAssertEqual(outcome.state, .completed)
        XCTAssertEqual(outcome.finalMessage, "已跳过创建提醒。要我改成日历事件吗？")
    }

    func testOrchestratorFeedsToolFailureBackToNextStep() async {
        let client = FakeLLMClient(
            completions: [
                AgentLLMCompletion(
                    assistantText: "我先读取今天日程。",
                    toolCalls: [
                        AgentToolCall(
                            id: "call-list",
                            name: "list_today_schedule",
                            arguments: [:]
                        ),
                    ]
                ),
                AgentLLMCompletion(
                    assistantText: "读取失败：请检查快捷指令 Moss List Today Schedule 是否存在。",
                    toolCalls: []
                ),
            ]
        )

        let registry = ToolRegistry(
            tools: [
                FakeErrorTool(
                    definition: AgentToolDefinition(
                        name: "list_today_schedule",
                        summary: "Read schedule",
                        sideEffectLevel: .readOnly,
                        inputSchema: .object([
                            "type": .string("object"),
                            "properties": .object([:]),
                        ])
                    )
                ),
            ]
        )

        let orchestrator = AgentOrchestrator(
            client: client,
            systemPrompt: "You are Moss.",
            toolRegistry: registry,
            configuration: .default
        )

        let outcome = await orchestrator.runTask(
            taskID: UUID(),
            goal: "今天有什么安排？",
            conversationContext: [],
            onEvent: { _ in },
            requestApproval: { _ in true }
        )

        XCTAssertEqual(outcome.state, .completed)
        XCTAssertEqual(outcome.finalMessage, "读取失败：请检查快捷指令 Moss List Today Schedule 是否存在。")

        let snapshots = await client.recordedMessages()
        XCTAssertGreaterThanOrEqual(snapshots.count, 2)
        XCTAssertTrue(snapshots[1].contains(where: { $0.role == "tool" }))
    }
}

private actor FakeLLMClient: AgentStepCompleting {
    private let completions: [AgentLLMCompletion]
    private var currentIndex = 0
    private var snapshots: [[ChatCompletionsMessageRequest]] = []

    init(completions: [AgentLLMCompletion]) {
        self.completions = completions
    }

    func completeAgentStep(
        messages: [ChatCompletionsMessageRequest],
        tools: [AgentToolDefinition]
    ) async throws -> AgentLLMCompletion {
        snapshots.append(messages)
        _ = tools

        guard currentIndex < completions.count else {
            return AgentLLMCompletion(assistantText: "Done", toolCalls: [])
        }

        let completion = completions[currentIndex]
        currentIndex += 1
        return completion
    }

    func streamAgentStep(
        messages: [ChatCompletionsMessageRequest],
        tools: [AgentToolDefinition],
        onDelta: @Sendable @escaping (String) async -> Void
    ) async throws -> AgentLLMCompletion {
        let completion = try await completeAgentStep(messages: messages, tools: tools)
        if let text = completion.assistantText {
            await onDelta(text)
        }
        return completion
    }

    func recordedMessages() -> [[ChatCompletionsMessageRequest]] {
        snapshots
    }
}

private struct FakeTool: AgentTool {
    let definition: AgentToolDefinition
    let output: String

    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult {
        _ = arguments
        return AgentToolExecutionResult(summary: output, rawOutput: output)
    }
}

private struct FakeErrorTool: AgentTool {
    let definition: AgentToolDefinition

    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult {
        _ = arguments
        throw AgentToolError.invalidArguments("Shortcut not found")
    }
}

private actor EventProbe {
    private var states: [AgentRunState] = []
    private var successfulInvocation = false
    private var approvalRequested = false

    func recordState(_ state: AgentRunState) {
        states.append(state)
    }

    func recordedStates() -> [AgentRunState] {
        states
    }

    func markSuccessfulInvocation() {
        successfulInvocation = true
    }

    func hasSuccessfulInvocation() -> Bool {
        successfulInvocation
    }

    func markApprovalRequested() {
        approvalRequested = true
    }

    func didRequestApproval() -> Bool {
        approvalRequested
    }
}
