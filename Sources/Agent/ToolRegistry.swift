import Foundation

actor ToolRegistry {
    private var tools: [String: any AgentTool]

    init(tools: [any AgentTool] = []) {
        self.tools = [:]
        for tool in tools {
            self.tools[tool.definition.name] = tool
        }
    }

    func register(_ tool: any AgentTool) {
        tools[tool.definition.name] = tool
    }

    func allDefinitions() -> [AgentToolDefinition] {
        tools.values
            .map(\.definition)
            .sorted(by: { lhs, rhs in
                lhs.name < rhs.name
            })
    }

    func sideEffectLevel(for toolName: String) -> AgentSideEffectLevel? {
        tools[toolName]?.definition.sideEffectLevel
    }

    func execute(call: AgentToolCall) async throws -> AgentToolExecutionResult {
        guard let tool = tools[call.name] else {
            throw AgentToolError.notFound(call.name)
        }

        return try await tool.execute(arguments: call.arguments)
    }
}
