import Foundation

struct ResponsesStreamEvent: Decodable, Sendable {
    let type: String?
    let delta: String?
    let text: String?
    let outputText: String?
    let response: ResponsesAPIResponse?

    enum CodingKeys: String, CodingKey {
        case type
        case delta
        case text
        case outputText = "output_text"
        case response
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
