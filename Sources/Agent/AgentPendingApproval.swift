import Foundation

struct AgentPendingApproval: Identifiable, Sendable {
    let id: UUID
    let taskID: UUID
    let call: AgentToolCall
    let sideEffectLevel: AgentSideEffectLevel
    let summary: String
    let requestedAt: Date

    init(
        id: UUID = UUID(),
        taskID: UUID,
        call: AgentToolCall,
        sideEffectLevel: AgentSideEffectLevel,
        summary: String,
        requestedAt: Date = .now
    ) {
        self.id = id
        self.taskID = taskID
        self.call = call
        self.sideEffectLevel = sideEffectLevel
        self.summary = summary
        self.requestedAt = requestedAt
    }
}
