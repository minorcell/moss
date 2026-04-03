import Foundation

actor LLMClient {
    private let configuration: LLMConfiguration
    private let session: URLSession
    private let journal: SessionJournal?

    init(
        configuration: LLMConfiguration,
        session: URLSession = .shared,
        journal: SessionJournal? = SessionJournal.shared
    ) {
        self.configuration = configuration
        self.session = session
        self.journal = journal
    }

    static func makeDefault(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        configurationStore: SQLiteConfigurationStore = .init(),
        journal: SessionJournal? = SessionJournal.shared
    ) -> LLMClient? {
        guard let configuration = LLMConfiguration.load(
            environment: environment,
            configurationStore: configurationStore
        ) else {
            return nil
        }

        return LLMClient(
            configuration: configuration,
            journal: journal
        )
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
            .map { "\($0.role): \($0.content)" }
            .joined(separator: "\n")
    }

    private func stream<Body: Encodable>(
        path: String,
        body: Body,
        onPayload: @escaping (Data) async throws -> Void
    ) async throws {
        let encodedBody = try JSONEncoder().encode(body)
        let bodyText = String(data: encodedBody, encoding: .utf8) ?? ""

        await journal?.logRequest(
            providerID: configuration.providerID,
            providerName: configuration.providerName,
            modelID: configuration.model,
            path: path,
            body: bodyText
        )

        let request = try makeRequest(path: path, body: encodedBody)
        let startedAt = Date.now

        do {
            let (bytes, response) = try await session.bytes(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                let latency = elapsedMS(since: startedAt)
                await journal?.logError(
                    providerID: configuration.providerID,
                    providerName: configuration.providerName,
                    modelID: configuration.model,
                    path: path,
                    message: LLMClientError.invalidResponse.localizedDescription,
                    latencyMS: latency
                )
                throw LLMClientError.invalidResponse
            }

            if (200..<300).contains(httpResponse.statusCode) == false {
                var responseData = Data()
                for try await byte in bytes {
                    responseData.append(byte)
                }

                let responseText = String(data: responseData, encoding: .utf8) ?? ""
                let latency = elapsedMS(since: startedAt)

                await journal?.logResponse(
                    providerID: configuration.providerID,
                    providerName: configuration.providerName,
                    modelID: configuration.model,
                    path: path,
                    status: httpResponse.statusCode,
                    body: responseText,
                    latencyMS: latency
                )

                await journal?.logError(
                    providerID: configuration.providerID,
                    providerName: configuration.providerName,
                    modelID: configuration.model,
                    path: path,
                    message: LLMClientError.nonSuccessfulHTTPStatus(httpResponse.statusCode, responseText).localizedDescription,
                    latencyMS: latency
                )

                throw LLMClientError.nonSuccessfulHTTPStatus(httpResponse.statusCode, responseText)
            }

            var rawStreamPayloads: [String] = []
            do {
                try await consumeStream(bytes: bytes) { payload in
                    if let payloadText = String(data: payload, encoding: .utf8), payloadText.isEmpty == false {
                        rawStreamPayloads.append(payloadText)
                    }
                    try await onPayload(payload)
                }

                let latency = elapsedMS(since: startedAt)
                await journal?.logResponse(
                    providerID: configuration.providerID,
                    providerName: configuration.providerName,
                    modelID: configuration.model,
                    path: path,
                    status: httpResponse.statusCode,
                    body: rawStreamPayloads.joined(separator: "\n"),
                    latencyMS: latency
                )
            } catch {
                let latency = elapsedMS(since: startedAt)
                await journal?.logError(
                    providerID: configuration.providerID,
                    providerName: configuration.providerName,
                    modelID: configuration.model,
                    path: path,
                    message: error.localizedDescription,
                    latencyMS: latency
                )
                throw error
            }
        } catch {
            if error is CancellationError {
                throw error
            }

            let latency = elapsedMS(since: startedAt)
            await journal?.logError(
                providerID: configuration.providerID,
                providerName: configuration.providerName,
                modelID: configuration.model,
                path: path,
                message: error.localizedDescription,
                latencyMS: latency
            )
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

    private func elapsedMS(since start: Date) -> Int {
        Int(Date.now.timeIntervalSince(start) * 1_000)
    }
}
