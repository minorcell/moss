import Foundation

enum DefaultToolRegistryFactory {
    static func makeDefaultRegistry() -> ToolRegistry {
        let runner = ProcessCommandRunner()
        return ToolRegistry(tools: [
            AppleScriptTool(runner: runner),
            ShellTool(runner: runner),
            ListShortcutsTool(runner: runner),
            RunShortcutTool(runner: runner),
        ])
    }
}
