import Foundation

enum SystemPromptProvider {
    struct PromptSet: Sendable {
        let system: String
    }

    enum PromptLoadError: LocalizedError {
        case missingFile(String)
        case unreadableFile(String)
        case emptyFile(String)

        var errorDescription: String? {
            switch self {
            case .missingFile:
                return "Required prompt resource is missing."
            case .unreadableFile:
                return "A prompt resource could not be read."
            case .emptyFile:
                return "A prompt resource is empty."
            }
        }
    }

    static func loadPromptSet(
        fileManager: FileManager = .default,
        currentDirectoryPath: String = FileManager.default.currentDirectoryPath
    ) throws -> PromptSet {
        let currentDirectoryURL = URL(fileURLWithPath: currentDirectoryPath, isDirectory: true)
        let promptsDirectoryURL = currentDirectoryURL.appending(path: "prompts", directoryHint: .isDirectory)

        let system = try loadPromptFile(
            name: "system.md",
            from: promptsDirectoryURL,
            fileManager: fileManager
        )
        let computerUse = try? loadPromptFile(
            name: "computer-use.md",
            from: promptsDirectoryURL,
            fileManager: fileManager
        )
        let combined = [system, computerUse].compactMap { $0 }.joined(separator: "\n\n---\n\n")
        return PromptSet(system: combined)
    }

    private static func loadPromptFile(
        name: String,
        from directoryURL: URL,
        fileManager: FileManager
    ) throws -> String {
        let fileURL = directoryURL.appending(path: name)
        let path = fileURL.path()

        guard fileManager.fileExists(atPath: path) else {
            throw PromptLoadError.missingFile(path)
        }

        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            throw PromptLoadError.unreadableFile(path)
        }

        guard let trimmed = content.trimmedNonEmpty else {
            throw PromptLoadError.emptyFile(path)
        }

        return trimmed
    }
}
