import Foundation

enum AgentToolError: LocalizedError {
    case notFound(String)
    case invalidArguments(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let name):
            return "Tool not found: \(name)"
        case .invalidArguments(let message):
            return message
        }
    }
}
