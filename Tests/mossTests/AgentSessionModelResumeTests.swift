import XCTest
@testable import moss

@MainActor
final class AgentSessionModelResumeTests: XCTestCase {
    func testFullResumeKeepsHistoryAndResetsRuntimeState() {
        let model = makeModel()
        model.archivedTurns = [
            makeCompletedTurn(goal: "goal-1", result: "done-1")
        ]
        model.currentTurn = makeCompletedTurn(goal: "goal-2", result: "done-2")
        model.runState = .executing
        model.runStateDetail = "Executing"
        model.isLoading = true
        model.streamingResponsePreview = "partial response"
        model.errorMessage = "temporary error"

        let collapsedAt = Date(timeIntervalSince1970: 1_000)
        model.onCollapse(at: collapsedAt)

        model.resumeOrStartSession(
            memoryMinutes: 7,
            now: collapsedAt.addingTimeInterval(30)
        )

        XCTAssertEqual(model.runState, .idle)
        XCTAssertEqual(model.runStateDetail, "Idle")
        XCTAssertFalse(model.isLoading)
        XCTAssertNil(model.streamingResponsePreview)
        XCTAssertNil(model.errorMessage)
        XCTAssertNil(model.currentTurn)
        XCTAssertEqual(model.archivedTurns.map(\.goal), ["goal-1", "goal-2"])
    }

    func testPartialResumeTrimsToRecentTurns() {
        let model = makeModel()
        model.archivedTurns = [
            makeCompletedTurn(goal: "goal-1", result: "done-1"),
            makeCompletedTurn(goal: "goal-2", result: "done-2"),
            makeCompletedTurn(goal: "goal-3", result: "done-3"),
            makeCompletedTurn(goal: "goal-4", result: "done-4"),
            makeCompletedTurn(goal: "goal-5", result: "done-5"),
        ]

        let collapsedAt = Date(timeIntervalSince1970: 2_000)
        model.onCollapse(at: collapsedAt)

        model.resumeOrStartSession(
            memoryMinutes: 10,
            now: collapsedAt.addingTimeInterval(5 * 60)
        )

        XCTAssertEqual(model.archivedTurns.map(\.goal), ["goal-3", "goal-4", "goal-5"])
    }

    func testExpiredResumeFullyResetsSessionState() {
        let model = makeModel()
        model.archivedTurns = [
            makeCompletedTurn(goal: "goal-1", result: "done-1"),
            makeCompletedTurn(goal: "goal-2", result: "done-2")
        ]
        model.currentTurn = makeCompletedTurn(goal: "goal-3", result: "done-3")
        model.runState = .failed
        model.runStateDetail = "Failed"
        model.errorMessage = "error"

        let collapsedAt = Date(timeIntervalSince1970: 3_000)
        model.onCollapse(at: collapsedAt)

        model.resumeOrStartSession(
            memoryMinutes: 5,
            now: collapsedAt.addingTimeInterval(6 * 60)
        )

        XCTAssertTrue(model.archivedTurns.isEmpty)
        XCTAssertNil(model.currentTurn)
        XCTAssertEqual(model.runState, .idle)
        XCTAssertEqual(model.runStateDetail, "Idle")
        XCTAssertNil(model.errorMessage)
    }

    func testResumeDropsIncompleteCurrentTurn() {
        let model = makeModel()
        model.archivedTurns = [
            makeCompletedTurn(goal: "goal-1", result: "done-1")
        ]
        model.currentTurn = ConversationTurn(
            goal: "unfinished-goal",
            runState: .executing,
            steps: [
                AgentStepRecord(
                    index: 1,
                    kind: .reasoning,
                    status: .running,
                    title: "Reasoning",
                    detail: "Working"
                )
            ]
        )

        let collapsedAt = Date(timeIntervalSince1970: 4_000)
        model.onCollapse(at: collapsedAt)

        model.resumeOrStartSession(
            memoryMinutes: 7,
            now: collapsedAt.addingTimeInterval(30)
        )

        XCTAssertNil(model.currentTurn)
        XCTAssertEqual(model.archivedTurns.map(\.goal), ["goal-1"])
    }

    func testAssistantTurnLinesDoNotDuplicateFinalMessageWhenFinalStepExists() {
        let model = makeModel()
        let finalText = "你好。"

        model.currentTurn = ConversationTurn(
            goal: "你好啊",
            runState: .completed,
            finalMessage: finalText,
            steps: [
                AgentStepRecord(
                    index: 1,
                    kind: .final,
                    status: .completed,
                    title: "Task completed",
                    detail: finalText
                )
            ]
        )

        let finalLines = model.assistantTurnLines.filter { line in
            if case .final = line.kind {
                return true
            }
            return false
        }

        XCTAssertEqual(finalLines.count, 1)
        XCTAssertEqual(finalLines.first?.text, finalText)
    }

    func testTurnMessagesPreferCurrentTurnWhenArchivedContainsSameTurnID() {
        let model = makeModel()
        let sharedID = UUID()

        model.archivedTurns = [
            ConversationTurn(
                id: sharedID,
                goal: "你好啊",
                runState: .completed,
                finalMessage: "旧结果"
            )
        ]
        model.currentTurn = ConversationTurn(
            id: sharedID,
            goal: "你好啊",
            runState: .completed,
            finalMessage: "新结果"
        )

        let messages = model.turnMessages
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages.first?.assistantLines.last?.text, "新结果")
    }

    private func makeModel() -> AgentSessionModel {
        AgentSessionModel(
            client: nil,
            store: nil,
            toolRegistry: ToolRegistry()
        )
    }

    private func makeCompletedTurn(goal: String, result: String) -> ConversationTurn {
        ConversationTurn(
            goal: goal,
            runState: .completed,
            finalMessage: result
        )
    }
}
