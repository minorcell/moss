import Foundation

struct AgentTurnLine: Identifiable, Sendable, Equatable {
    enum Kind: Sendable, Equatable {
        case reasoning
        case tool(name: String, status: AgentStepStatus)
        case final
        case failure
    }

    let id: String
    let kind: Kind
    let text: String

    init(id: String, kind: Kind, text: String) {
        self.id = id
        self.kind = kind
        self.text = text
    }
}
