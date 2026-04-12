import Foundation

enum DefaultToolRegistryFactory {
    static func makeDefaultRegistry(
        subprocessSupervisor: SubprocessSupervisor = SubprocessSupervisor()
    ) -> ToolRegistry {
        let runner = ProcessCommandRunner(
            supervisor: subprocessSupervisor,
            scope: .tooling
        )
        return ToolRegistry(tools: [
            AppleScriptTool(runner: runner),
            ShellTool(runner: runner),
            ListShortcutsTool(runner: runner),
            RunShortcutTool(runner: runner),
            ObserveUITool(),
            ActUITool(),
        ])
    }
}
