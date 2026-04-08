import Foundation

// MARK: - ListShortcutsTool

struct ListShortcutsTool: AgentTool {
    private let runner: any CommandRunning

    let definition = AgentToolDefinition(
        name: "list_shortcuts",
        summary: "List all Apple Shortcuts installed on this Mac. Call this to discover shortcut names before using run_shortcut.",
        sideEffectLevel: .readOnly,
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([:]),
            "required": .array([]),
            "additionalProperties": .bool(false),
        ])
    )

    init(runner: any CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult {
        let result = try await runner.run(executable: "/usr/bin/env", arguments: ["shortcuts", "list"])

        if result.exitCode != 0 {
            let err = result.stderr.trimmedNonEmpty ?? "shortcuts CLI unavailable on this system."
            return AgentToolExecutionResult(summary: err, rawOutput: err)
        }

        let names = result.stdout
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard names.isEmpty == false else {
            let msg = "No Shortcuts found on this Mac."
            return AgentToolExecutionResult(summary: msg, rawOutput: msg)
        }

        let output = names.joined(separator: "\n")
        return AgentToolExecutionResult(
            summary: "\(names.count) shortcut(s) available.",
            rawOutput: output
        )
    }
}

// MARK: - RunShortcutTool

struct RunShortcutTool: AgentTool {
    private let runner: any CommandRunning

    let definition = AgentToolDefinition(
        name: "run_shortcut",
        summary: "Run an Apple Shortcut by its exact name. Use list_shortcuts first to get valid names. Optionally provide text input passed to the shortcut.",
        sideEffectLevel: .readOnly,
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "name": .object([
                    "type": .string("string"),
                    "description": .string("Exact name of the Apple Shortcut to run (case-sensitive)."),
                ]),
                "input": .object([
                    "type": .string("string"),
                    "description": .string("Optional text input to pass into the shortcut."),
                ]),
            ]),
            "required": .array([.string("name")]),
            "additionalProperties": .bool(false),
        ])
    )

    init(runner: any CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult {
        guard let name = arguments["name"]?.trimmedNonEmpty else {
            throw AgentToolError.invalidArguments("name is required")
        }

        var args = ["shortcuts", "run", name]
        var tempFileURL: URL?

        defer {
            if let url = tempFileURL {
                try? FileManager.default.removeItem(at: url)
            }
        }

        if let input = arguments["input"]?.trimmedNonEmpty {
            let fileURL = URL.temporaryDirectory
                .appending(path: "moss-shortcut-\(UUID().uuidString).txt")
            try input.write(to: fileURL, atomically: true, encoding: .utf8)
            tempFileURL = fileURL
            args.append(contentsOf: ["--input-path", fileURL.path()])
        }

        let result = try await runner.run(executable: "/usr/bin/env", arguments: args)

        let output = [result.stdout.trimmedNonEmpty, result.stderr.trimmedNonEmpty]
            .compactMap { $0 }
            .joined(separator: "\n")

        if result.exitCode != 0 {
            let err = output.trimmedNonEmpty ?? "Shortcut '\(name)' failed."
            return AgentToolExecutionResult(summary: err, rawOutput: err)
        }

        let response = output.trimmedNonEmpty ?? "Shortcut '\(name)' completed with no output."
        return AgentToolExecutionResult(summary: response, rawOutput: response)
    }
}
