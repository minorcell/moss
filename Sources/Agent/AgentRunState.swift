import Foundation

enum AgentRunState: String, Codable, Sendable {
    case idle
    case planning
    case executing
    case waitingApproval
    case completed
    case failed
    case cancelled
}
