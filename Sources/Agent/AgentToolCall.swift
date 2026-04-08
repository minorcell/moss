import Foundation

struct AgentToolCall: Sendable {
    let id: String
    let name: String
    let arguments: [String: String]
    let argumentsJSON: String

    init(
        id: String = UUID().uuidString,
        name: String,
        arguments: [String: String],
        argumentsJSON: String? = nil
    ) {
        self.id = id
        self.name = name
        self.arguments = arguments
        self.argumentsJSON = argumentsJSON ?? Self.encodeArguments(arguments)
    }

    var argumentsSummary: String {
        guard arguments.isEmpty == false else {
            return "{}"
        }

        let segments = arguments
            .keys
            .sorted()
            .map { key in
                let value = arguments[key] ?? ""
                return "\(key)=\(value)"
            }

        return segments.joined(separator: ", ")
    }

    private static func encodeArguments(_ arguments: [String: String]) -> String {
        guard let data = try? JSONEncoder().encode(arguments),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}
