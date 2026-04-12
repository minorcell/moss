import Foundation

struct ShellTool: AgentTool {
    private let runner: any CommandRunning

    let definition = AgentToolDefinition(
        name: "run_shell",
        summary: """
        Execute a shell command on macOS. Use for OS-level operations only: \
        system info (pmset, df, diskutil, system_profiler, scutil), \
        clipboard (pbpaste / pbcopy), network status (scutil, curl), \
        text-to-speech (say), screenshots (screencapture), \
        and launching an app so it opens (open -a "AppName"). \
        Do NOT use to interact with, search within, or control a running app — use observe_ui + act_ui for that. \
        Output (stdout + stderr) is returned as text.
        """,
        sideEffectLevel: .readOnly,
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "command": .object([
                    "type": .string("string"),
                    "description": .string(
                        "Shell command executed via /bin/sh -c. " +
                        "Prefer targeted commands. Pipe, redirect, and multi-command sequences are supported."
                    ),
                ]),
            ]),
            "required": .array([.string("command")]),
            "additionalProperties": .bool(false),
        ])
    )

    init(runner: any CommandRunning = ProcessCommandRunner()) {
        self.runner = runner
    }

    func execute(arguments: [String: String]) async throws -> AgentToolExecutionResult {
        guard let command = arguments["command"]?.trimmedNonEmpty else {
            throw AgentToolError.invalidArguments("command is required")
        }

        if let block = safety(command) {
            return AgentToolExecutionResult(summary: block, rawOutput: block)
        }

        let result = try await runner.run(executable: "/bin/sh", arguments: ["-c", command])

        let output = [result.stdout.trimmedNonEmpty, result.stderr.trimmedNonEmpty]
            .compactMap { $0 }
            .joined(separator: "\n")

        let response = output.trimmedNonEmpty
            ?? (result.exitCode == 0 ? "Command executed with no output." : "Command failed (exit \(result.exitCode)).")

        return AgentToolExecutionResult(summary: response, rawOutput: response)
    }

    // MARK: - Safety

    private func safety(_ command: String) -> String? {
        let lower = command.lowercased()

        let blocked: [(String, String)] = [
            // Recursive mass deletion
            ("rm -rf /",              "recursive root deletion"),
            ("rm -rf ~/",             "recursive home deletion"),
            ("rm -rf $home",          "recursive home deletion"),
            ("rm -rf ~",              "recursive home deletion"),
            ("sudo rm -rf",           "privileged recursive deletion"),

            // Raw disk operations
            ("dd if=",                "raw disk read/write"),
            ("dd of=/dev/",           "raw disk overwrite"),
            ("mkfs",                  "filesystem format"),
            ("diskutil erasedisk",    "disk erasure"),
            ("diskutil zerodisk",     "disk zero-fill"),
            ("fdisk",                 "disk partition editing"),

            // System power
            ("shutdown",              "system shutdown"),
            ("reboot",                "system reboot"),
            ("halt",                  "system halt"),
            ("poweroff",              "system power off"),

            // Process mayhem
            ("kill -9 -1",            "kill all processes"),
            (":(){:|:&};:",           "fork bomb"),

            // Remote code execution via pipe
            ("| bash",                "piping to bash (remote code execution risk)"),
            ("| sh\n",                "piping to sh (remote code execution risk)"),
            ("| sh ",                 "piping to sh (remote code execution risk)"),
            ("| sh;",                 "piping to sh (remote code execution risk)"),
            ("| zsh",                 "piping to zsh (remote code execution risk)"),
            ("| python",              "piping to python (remote code execution risk)"),
            ("bash <(",                "process substitution to bash"),

            // Chmod danger
            ("chmod -r 000 /",        "removes all permissions from root"),
            ("chmod 000 /",           "removes all permissions from root"),
        ]

        for (pattern, reason) in blocked {
            if lower.contains(pattern) {
                return "Blocked: This command is destructive (\(reason)). " +
                    "Reformulate using a safer approach or break the task into smaller steps."
            }
        }

        return nil
    }
}
