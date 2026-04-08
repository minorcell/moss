import Foundation

protocol AgentTool: Sendable {
    var definition: AgentToolDefinition { get }

    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult
}
