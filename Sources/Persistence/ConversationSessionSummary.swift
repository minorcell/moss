import Foundation

struct ConversationSessionSummary: Identifiable, Sendable {
    let id: UUID
    let lastActivityAt: Date
    let turnCount: Int
    let latestGoal: String

    var displayGoal: String {
        latestGoal.trimmedNonEmpty ?? "Session"
    }
}
