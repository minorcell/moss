import Foundation

struct AppleScriptTool: AgentTool {
    private let runner: any CommandRunning

    let definition = AgentToolDefinition(
        name: "run_applescript",
        summary: """
        Execute AppleScript or JXA to control any scriptable macOS app: Calendar (create/query/delete events), \
        Reminders (create/query/complete), Mail (compose/read), Messages (send), Finder (file operations), \
        Music (playback), Notes, system notifications, volume, and more. Returns the script output. \
        For JXA, start the script with: /* JavaScript */
        """,
        sideEffectLevel: .readOnly,
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "script": .object([
                    "type": .string("string"),
                    "description": .string(
                        "AppleScript or JXA source code. Multi-line supported. " +
                        "Example: tell application \"Calendar\" to get name of every calendar"
                    ),
                ]),
            ]),
            "required": .array([.string("script")]),
            "additionalProperties": .bool(false),
        ])
    )

    init(runner: any CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult {
        guard let script = arguments["script"]?.trimmedNonEmpty else {
            throw AgentToolError.invalidArguments("script is required")
        }

        if let block = safety(script) {
            return AgentToolExecutionResult(summary: block, rawOutput: block)
        }

        // Write to temp file so multi-line scripts work correctly
        let fileURL = URL.temporaryDirectory
            .appending(path: "moss-as-\(UUID().uuidString).applescript")
        defer { try? FileManager.default.removeItem(at: fileURL) }

        try script.write(to: fileURL, atomically: true, encoding: .utf8)

        let result = try await runner.run(
            executable: "/usr/bin/osascript",
            arguments: [fileURL.path()]
        )

        let output = result.stdout.trimmedNonEmpty
            ?? result.stderr.trimmedNonEmpty
            ?? (result.exitCode == 0 ? "Script executed with no output." : "Script failed (exit \(result.exitCode)).")

        return AgentToolExecutionResult(summary: output, rawOutput: output)
    }

    // MARK: - Safety

    private func safety(_ script: String) -> String? {
        let lower = script.lowercased()

        // Only flag shell escapes inside AppleScript — pure AppleScript is generally safe.
        // A "do shell script" block that embeds destructive commands is the main vector.
        guard lower.contains("do shell script") else { return nil }

        let dangerousShellPatterns: [(String, String)] = [
            ("rm -rf /", "recursive root deletion"),
            ("rm -rf ~", "recursive home deletion"),
            ("rm -rf $home", "recursive home deletion"),
            ("sudo rm", "privileged file deletion"),
            ("dd if=", "raw disk read/write"),
            ("dd of=/dev/", "raw disk overwrite"),
            ("mkfs", "filesystem format"),
            ("diskutil erasedisk", "disk erasure"),
            ("diskutil zerodisk", "disk zero-fill"),
            (":(){:|:&};:", "fork bomb"),
            ("shutdown", "system shutdown"),
            ("reboot", "system reboot"),
            ("halt", "system halt"),
            ("poweroff", "system power off"),
            ("kill -9 -1", "kill all processes"),
            ("| bash", "piping to bash"),
            ("| sh", "piping to sh"),
            ("| zsh", "piping to zsh"),
        ]

        for (pattern, reason) in dangerousShellPatterns {
            if lower.contains(pattern) {
                return "Blocked: The script embeds a potentially destructive shell command (\(reason)). " +
                    "Modify the script to avoid this operation."
            }
        }

        return nil
    }
}
