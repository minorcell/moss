import Foundation

struct AgentToolDefinition: Sendable {
    let name: String
    let summary: String
    let sideEffectLevel: AgentSideEffectLevel
    let inputSchema: JSONValue
}
