import Foundation

struct AgentRunOutcome: Sendable {
    let state: AgentRunState
    let finalMessage: String?
    let errorMessage: String?
}
