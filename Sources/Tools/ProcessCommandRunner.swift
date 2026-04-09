import Foundation

actor ProcessCommandRunner: CommandRunning {
    private let supervisor: SubprocessSupervisor
    private let scope: SubprocessScope

    init(
        supervisor: SubprocessSupervisor = SubprocessSupervisor(),
        scope: SubprocessScope = .tooling
    ) {
        self.supervisor = supervisor
        self.scope = scope
    }

    func run(executable: String, arguments: [String]) async throws -> CommandResult {
        try await supervisor.run(
            SubprocessRequest(
                executable: executable,
                arguments: arguments,
                scope: scope,
                captureOutput: true
            )
        )
    }
}
