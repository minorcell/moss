import Foundation

// MARK: - Supporting types

enum LLMClientError: LocalizedError {
    case invalidResponse
    case nonSuccessfulHTTPStatus(Int, String)
    case emptyModelResponse
    case decodingFailure(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "The model service returned an unrecognized response."
        case let .nonSuccessfulHTTPStatus(code, message):
            if message.trimmedNonEmpty == nil {
                "The model service returned HTTP status \(code)."
            } else {
                "The model service returned HTTP status \(code): \(message)."
            }
        case .emptyModelResponse:
            "The model service returned no usable text."
        case .decodingFailure(let reason):
            "Failed to decode model response: \(reason)"
        }
    }
}

struct AgentLLMCompletion: Sendable {
    let assistantText: String?
    let toolCalls: [AgentToolCall]
}

protocol AgentStepCompleting: Sendable {
    func completeAgentStep(
        messages: [ChatCompletionsMessageRequest],
        tools: [AgentToolDefinition]
    ) async throws -> AgentLLMCompletion
}

// MARK: - LLMClient

actor LLMClient {
    private let configuration: LLMConfiguration
    private let session: URLSession

    init(
        configuration: LLMConfiguration,
        session: URLSession = .shared
    ) {
        self.configuration = configuration
        self.session = session
    }

    static func makeDefault(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        configurationStore: SQLiteConfigurationStore = .init()
    ) -> LLMClient? {
        guard let configuration = LLMConfiguration.load(
            environment: environment,
            configurationStore: configurationStore
        ) else {
            return nil
        }

        return LLMClient(configuration: configuration)
    }

    func streamReply(
        messages: [ChatCompletionsMessageRequest],
        onDelta: @Sendable @escaping (String) async -> Void
    ) async throws {
        do {
            try await streamFromChatCompletions(messages: messages, onDelta: onDelta)
        } catch {
            if error is CancellationError {
                throw error
            }

            try await streamFromResponsesAPI(messages: messages, onDelta: onDelta)
        }
    }

    func completeAgentStep(
        messages: [ChatCompletionsMessageRequest],
        tools: [AgentToolDefinition]
    ) async throws -> AgentLLMCompletion {
        let requestBody = ChatCompletionsRequest(
            model: configuration.model,
            messages: messages,
            tools: tools.map {
                ChatCompletionsToolDefinitionRequest(
                    name: $0.name,
                    description: $0.summary,
                    parameters: $0.inputSchema
                )
            }
        )

        let response: ChatCompletionsResponse = try await request(
            path: "chat/completions",
            body: requestBody
        )

        guard let choice = response.choices.first else {
            throw LLMClientError.emptyModelResponse
        }

        let assistantText = choice.message.content?.textValue?.trimmedNonEmpty
        let toolCalls = try (choice.message.toolCalls ?? []).map(parseAgentToolCall)

        guard assistantText != nil || toolCalls.isEmpty == false else {
            throw LLMClientError.emptyModelResponse
        }

        return AgentLLMCompletion(
            assistantText: assistantText,
            toolCalls: toolCalls
        )
    }

    private func parseAgentToolCall(_ call: ChatCompletionsToolCall) throws -> AgentToolCall {
        let callID = call.id?.trimmedNonEmpty ?? UUID().uuidString
        let callName = call.function.name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard callName.isEmpty == false else {
            throw LLMClientError.decodingFailure("Tool call missing function name.")
        }

        let arguments = try parseArgumentsJSON(call.function.arguments)

        return AgentToolCall(
            id: callID,
            name: callName,
            arguments: arguments,
            argumentsJSON: call.function.arguments
        )
    }

    private func parseArgumentsJSON(_ rawArguments: String) throws -> [String: String] {
        let trimmed = rawArguments.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else {
            return [:]
        }

        guard let data = trimmed.data(using: .utf8) else {
            throw LLMClientError.decodingFailure("Tool arguments are not valid UTF-8.")
        }

        let decoded = try JSONDecoder().decode([String: JSONValue].self, from: data)
        return decoded.mapValues(\.stringValue)
    }

    private func streamFromChatCompletions(
        messages: [ChatCompletionsMessageRequest],
        onDelta: @Sendable @escaping (String) async -> Void
    ) async throws {
        let requestBody = ChatCompletionsRequest(
            model: configuration.model,
            messages: messages,
            stream: true
        )

        var hasStreamedContent = false

        try await stream(path: "chat/completions", body: requestBody) { payload in
            let chunk = try JSONDecoder().decode(ChatCompletionsStreamChunk.self, from: payload)
            let delta = chunk.choices
                .compactMap { $0.delta.content?.textValue }
                .joined()

            if delta.isEmpty == false {
                hasStreamedContent = true
                await onDelta(delta)
            }
        }

        guard hasStreamedContent else {
            throw LLMClientError.emptyModelResponse
        }
    }

    private func streamFromResponsesAPI(
        messages: [ChatCompletionsMessageRequest],
        onDelta: @Sendable @escaping (String) async -> Void
    ) async throws {
        let requestBody = ResponsesAPIRequest(
            model: configuration.model,
            input: flattenedPrompt(from: messages),
            stream: true
        )

        var hasStreamedContent = false
        var fallbackText: String?

        try await stream(path: "responses", body: requestBody) { payload in
            let event = try JSONDecoder().decode(ResponsesStreamEvent.self, from: payload)

            if let delta = event.delta, delta.isEmpty == false {
                hasStreamedContent = true
                await onDelta(delta)
                return
            }

            if let type = event.type,
               type.contains("delta"),
               let textDelta = event.text,
               textDelta.isEmpty == false {
                hasStreamedContent = true
                await onDelta(textDelta)
                return
            }

            if let outputText = event.outputText?.trimmedNonEmpty {
                fallbackText = outputText
                return
            }

            if let eventText = event.text?.trimmedNonEmpty {
                fallbackText = eventText
                return
            }

            if let responseText = event.response?.extractedText {
                fallbackText = responseText
            }
        }

        if hasStreamedContent == false {
            guard let fallbackText else {
                throw LLMClientError.emptyModelResponse
            }

            await onDelta(fallbackText)
        }
    }

    private func flattenedPrompt(from messages: [ChatCompletionsMessageRequest]) -> String {
        messages
            .map { message in
                "\(message.role): \(message.content ?? "")"
            }
            .joined(separator: "\n")
    }

    private func request<Body: Encodable, Response: Decodable>(
        path: String,
        body: Body
    ) async throws -> Response {
        let encodedBody = try JSONEncoder().encode(body)
        let request = try makeRequest(path: path, body: encodedBody)

        do {
            let (data, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw LLMClientError.invalidResponse
            }

            let responseText = String(data: data, encoding: .utf8) ?? ""

            if (200..<300).contains(httpResponse.statusCode) == false {
                throw LLMClientError.nonSuccessfulHTTPStatus(httpResponse.statusCode, responseText)
            }

            do {
                return try JSONDecoder().decode(Response.self, from: data)
            } catch {
                throw LLMClientError.decodingFailure(error.localizedDescription)
            }
        } catch {
            if error is CancellationError { throw error }
            throw error
        }
    }

    private func stream<Body: Encodable>(
        path: String,
        body: Body,
        onPayload: @escaping (Data) async throws -> Void
    ) async throws {
        let encodedBody = try JSONEncoder().encode(body)
        let request = try makeRequest(path: path, body: encodedBody)

        do {
            let (bytes, response) = try await session.bytes(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw LLMClientError.invalidResponse
            }

            if (200..<300).contains(httpResponse.statusCode) == false {
                var responseData = Data()
                for try await byte in bytes { responseData.append(byte) }
                let responseText = String(data: responseData, encoding: .utf8) ?? ""
                throw LLMClientError.nonSuccessfulHTTPStatus(httpResponse.statusCode, responseText)
            }

            do {
                try await consumeStream(bytes: bytes) { payload in
                    try await onPayload(payload)
                }
            } catch {
                throw error
            }
        } catch {
            if error is CancellationError { throw error }
            throw error
        }
    }

    private func consumeStream(
        bytes: URLSession.AsyncBytes,
        onPayload: @escaping (Data) async throws -> Void
    ) async throws {
        var didReceivePayload = false

        for try await line in bytes.lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmedLine.isEmpty == false else { continue }

            let payloadText: String
            if trimmedLine.hasPrefix("data:") {
                payloadText = String(trimmedLine.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            } else {
                payloadText = trimmedLine
            }

            guard payloadText.isEmpty == false else { continue }
            if payloadText == "[DONE]" { break }

            guard let firstCharacter = payloadText.first,
                  firstCharacter == "{" || firstCharacter == "[" else {
                continue
            }

            guard let payloadData = payloadText.data(using: .utf8) else {
                continue
            }

            try await onPayload(payloadData)
            didReceivePayload = true
        }

        if didReceivePayload == false {
            throw LLMClientError.emptyModelResponse
        }
    }

    private func makeRequest(path: String, body: Data) throws -> URLRequest {
        let endpoint = configuration.baseURL.appending(path: path)

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = body

        return request
    }

}

extension LLMClient: AgentStepCompleting {}
