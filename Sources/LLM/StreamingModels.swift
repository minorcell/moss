import Foundation

struct ResponsesStreamEvent: Decodable, Sendable {
    let type: String?
    let delta: String?
    let text: String?
    let status: String?
    let outputText: String?
    let toolName: String?
    let arguments: String?
    let result: String?
    let response: ResponsesAPIResponse?

    enum CodingKeys: String, CodingKey {
        case type
        case delta
        case text
        case status
        case outputText = "output_text"
        case toolName = "tool_name"
        case arguments
        case result
        case response
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        delta = try container.decodeIfPresent(String.self, forKey: .delta)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        outputText = try container.decodeIfPresent(String.self, forKey: .outputText)
        toolName = try container.decodeIfPresent(String.self, forKey: .toolName)
        arguments = try container.decodeFlexibleString(forKey: .arguments)
        result = try container.decodeFlexibleString(forKey: .result)
        response = try container.decodeIfPresent(ResponsesAPIResponse.self, forKey: .response)
    }
}

struct ChatCompletionsStreamChunk: Decodable, Sendable {
    let choices: [ChatCompletionsStreamChoice]
}

struct ChatCompletionsStreamChoice: Decodable, Sendable {
    let delta: ChatCompletionsStreamDelta
}

struct ChatCompletionsStreamDelta: Decodable, Sendable {
    let content: ChatCompletionsDeltaContent?
    let toolCalls: [ChatCompletionsStreamToolCallDelta]?

    enum CodingKeys: String, CodingKey {
        case content
        case toolCalls = "tool_calls"
    }
}

struct ChatCompletionsStreamToolCallDelta: Decodable, Sendable {
    let index: Int
    let id: String?
    let function: ChatCompletionsStreamFunctionDelta?
}

struct ChatCompletionsStreamFunctionDelta: Decodable, Sendable {
    let name: String?
    let arguments: String?
}

enum ChatCompletionsDeltaContent: Decodable, Sendable {
    case plainText(String)
    case richText([ChatCompletionsContentPart])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if let text = try? container.decode(String.self) {
            self = .plainText(text)
            return
        }

        let parts = try container.decode([ChatCompletionsContentPart].self)
        self = .richText(parts)
    }

    var textValue: String? {
        switch self {
        case let .plainText(text):
            return text
        case let .richText(parts):
            let merged = parts.compactMap(\.text).joined()
            return merged.isEmpty ? nil : merged
        }
    }
}

private extension KeyedDecodingContainer where Key == ResponsesStreamEvent.CodingKeys {
    func decodeFlexibleString(forKey key: Key) throws -> String? {
        if let string = try? decode(String.self, forKey: key) {
            return string
        }

        if let dictionary = try? decode([String: String].self, forKey: key),
           let data = try? JSONEncoder().encode(dictionary),
           let text = String(data: data, encoding: .utf8) {
            return text
        }

        if let array = try? decode([String].self, forKey: key),
           let data = try? JSONEncoder().encode(array),
           let text = String(data: data, encoding: .utf8) {
            return text
        }

        return nil
    }
}
