import Foundation

struct AgentStepRecord: Identifiable, Codable, Sendable {
    let id: UUID
    let index: Int
    let kind: AgentStepKind
    let status: AgentStepStatus
    let title: String
    let detail: String
    let reason: String?
    let createdAt: Date

    init(
        id: UUID = UUID(),
        index: Int,
        kind: AgentStepKind,
        status: AgentStepStatus,
        title: String,
        detail: String,
        reason: String? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.index = index
        self.kind = kind
        self.status = status
        self.title = title
        self.detail = detail
        self.reason = reason
        self.createdAt = createdAt
    }
}
