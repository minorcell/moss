import Foundation

struct ChatCompletionsRequest: Encodable, Sendable {
    let model: String
    let messages: [ChatCompletionsMessageRequest]
    let stream: Bool?

    init(model: String, messages: [ChatCompletionsMessageRequest], stream: Bool? = nil) {
        self.model = model
        self.messages = messages
        self.stream = stream
    }
}

struct ChatCompletionsMessageRequest: Encodable, Sendable {
    let role: String
    let content: String
}

struct ChatCompletionsResponse: Decodable, Sendable {
    let choices: [ChatCompletionsChoice]

    var extractedText: String? {
        choices.first?.message.content.textValue?.trimmedNonEmpty
    }
}

struct ChatCompletionsChoice: Decodable, Sendable {
    let message: ChatCompletionsMessage
}

struct ChatCompletionsMessage: Decodable, Sendable {
    let content: ChatCompletionsContent
}

enum ChatCompletionsContent: Decodable, Sendable {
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
            return text.trimmedNonEmpty
        case let .richText(parts):
            let merged = parts
                .compactMap(\.text)
                .compactMap(\.trimmedNonEmpty)
                .joined(separator: "\n")
            return merged.trimmedNonEmpty
        }
    }
}

struct ChatCompletionsContentPart: Decodable, Sendable {
    let type: String?
    let text: String?
}
