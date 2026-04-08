import Foundation

enum AgentStepStatus: String, Codable, Sendable {
    case pending
    case running
    case completed
    case failed
    case blocked
}
