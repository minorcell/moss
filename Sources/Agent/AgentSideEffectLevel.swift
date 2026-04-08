import Foundation

enum AgentSideEffectLevel: String, Codable, Sendable {
    case readOnly
    case localWrite
    case externalAction
}
