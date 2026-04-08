import Foundation

struct ChatCompletionsRequest: Encodable, Sendable {
    let model: String
    let messages: [ChatCompletionsMessageRequest]
    let tools: [ChatCompletionsToolDefinitionRequest]?
    let stream: Bool?

    init(
        model: String,
        messages: [ChatCompletionsMessageRequest],
        tools: [ChatCompletionsToolDefinitionRequest]? = nil,
        stream: Bool? = nil
    ) {
        self.model = model
        self.messages = messages
        self.tools = tools
        self.stream = stream
    }
}

struct ChatCompletionsMessageRequest: Encodable, Sendable {
    let role: String
    let content: String?
    let name: String?
    let toolCallID: String?
    let toolCalls: [ChatCompletionsToolCallRequest]?

    init(role: String, content: String) {
        self.init(role: role, content: content as String?)
    }

    init(
        role: String,
        content: String? = nil,
        name: String? = nil,
        toolCallID: String? = nil,
        toolCalls: [ChatCompletionsToolCallRequest]? = nil
    ) {
        self.role = role
        self.content = content
        self.name = name
        self.toolCallID = toolCallID
        self.toolCalls = toolCalls
    }

    enum CodingKeys: String, CodingKey {
        case role
        case content
        case name
        case toolCallID = "tool_call_id"
        case toolCalls = "tool_calls"
    }
}

struct ChatCompletionsToolDefinitionRequest: Encodable, Sendable {
    let type: String
    let function: ChatCompletionsFunctionDefinitionRequest

    init(
        name: String,
        description: String,
        parameters: JSONValue
    ) {
        self.type = "function"
        self.function = ChatCompletionsFunctionDefinitionRequest(
            name: name,
            description: description,
            parameters: parameters
        )
    }
}

struct ChatCompletionsFunctionDefinitionRequest: Encodable, Sendable {
    let name: String
    let description: String
    let parameters: JSONValue
}

struct ChatCompletionsToolCallRequest: Encodable, Sendable {
    let id: String
    let type: String
    let function: ChatCompletionsFunctionCallRequest

    init(id: String, name: String, argumentsJSON: String) {
        self.id = id
        self.type = "function"
        self.function = ChatCompletionsFunctionCallRequest(name: name, arguments: argumentsJSON)
    }
}

struct ChatCompletionsFunctionCallRequest: Encodable, Sendable {
    let name: String
    let arguments: String
}

struct ChatCompletionsResponse: Decodable, Sendable {
    let choices: [ChatCompletionsChoice]

    var extractedText: String? {
        choices.first?.message.content?.textValue?.trimmedNonEmpty
    }
}

struct ChatCompletionsChoice: Decodable, Sendable {
    let message: ChatCompletionsMessage
    let finishReason: String?

    enum CodingKeys: String, CodingKey {
        case message
        case finishReason = "finish_reason"
    }
}

struct ChatCompletionsMessage: Decodable, Sendable {
    let role: String?
    let content: ChatCompletionsContent?
    let toolCalls: [ChatCompletionsToolCall]?

    enum CodingKeys: String, CodingKey {
        case role
        case content
        case toolCalls = "tool_calls"
    }
}

struct ChatCompletionsToolCall: Decodable, Sendable {
    let id: String?
    let type: String?
    let function: ChatCompletionsFunctionCall
}

struct ChatCompletionsFunctionCall: Decodable, Sendable {
    let name: String
    let arguments: String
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
