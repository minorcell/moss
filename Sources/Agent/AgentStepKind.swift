import Foundation

enum AgentStepKind: String, Codable, Sendable {
    case planning
    case reasoning
    case toolCall
    case toolResult
    case status
    case final
}
