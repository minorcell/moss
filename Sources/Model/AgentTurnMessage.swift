import Foundation

struct AgentTurnMessage: Identifiable, Sendable, Equatable {
    let id: UUID
    let userText: String
    let assistantLines: [AgentTurnLine]

    init(id: UUID, userText: String, assistantLines: [AgentTurnLine]) {
        self.id = id
        self.userText = userText
        self.assistantLines = assistantLines
    }
}
