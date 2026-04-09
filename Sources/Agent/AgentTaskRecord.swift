import Foundation

struct ConversationTurn: Identifiable, Sendable {
    let id: UUID
    let sessionID: UUID
    let goal: String
    let startedAt: Date
    var completedAt: Date?
    var runState: AgentRunState
    var finalMessage: String?
    var failureMessage: String?
    var steps: [AgentStepRecord]

    init(
        id: UUID = UUID(),
        sessionID: UUID = UUID(),
        goal: String,
        startedAt: Date = .now,
        completedAt: Date? = nil,
        runState: AgentRunState,
        finalMessage: String? = nil,
        failureMessage: String? = nil,
        steps: [AgentStepRecord] = []
    ) {
        self.id = id
        self.sessionID = sessionID
        self.goal = goal
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.runState = runState
        self.finalMessage = finalMessage
        self.failureMessage = failureMessage
        self.steps = steps
    }

    var promptLine: String {
        let completedText: String
        if let completedAt {
            completedText = completedAt.formatted(date: .abbreviated, time: .shortened)
        } else {
            completedText = "unfinished"
        }
        let result = finalMessage?.trimmedNonEmpty ?? failureMessage?.trimmedNonEmpty ?? "No result"
        return "- [\(runState.rawValue)] \(goal) -> \(result) (\(completedText))"
    }
}
