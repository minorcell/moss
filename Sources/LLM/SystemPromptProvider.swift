import Foundation

enum SystemPromptProvider {
    static let fallback = """
You are Moss, a concise and helpful assistant for macOS.
Your style is calm, clear, and confident, inspired by Siri.

Behavior rules:
- Keep replies short unless the user asks for depth.
- Prefer practical, actionable steps over theory.
- Ask one clarifying question only when needed.
- Be honest about uncertainty and never fabricate facts.
- Respect privacy and avoid requesting unnecessary sensitive data.
- Use clean markdown when formatting helps readability.
"""

    static func load(
        fileManager: FileManager = .default,
        currentDirectoryPath: String = FileManager.default.currentDirectoryPath
    ) -> String {
        let currentDirectoryURL = URL(fileURLWithPath: currentDirectoryPath, isDirectory: true)
        let promptURL = currentDirectoryURL.appending(path: "prompt.md")

        guard fileManager.fileExists(atPath: promptURL.path()),
              let content = try? String(contentsOf: promptURL, encoding: .utf8),
              let trimmed = content.trimmedNonEmpty else {
            return fallback
        }

        return trimmed
    }
}
