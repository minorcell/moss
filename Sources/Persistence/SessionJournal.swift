import Foundation

struct SessionLogRecord: Codable, Sendable {
    let timestamp: String
    let event: String
    let role: String?
    let content: String?
    let providerID: String?
    let providerName: String?
    let modelID: String?
    let requestPath: String?
    let requestBody: String?
    let responseStatus: Int?
    let responseBody: String?
    let latencyMS: Int?
    let error: String?
}

actor SessionJournal {
    static let shared = SessionJournal()

    private let fileManager = FileManager.default

    func loadConversationMessages() -> [ChatCompletionsMessageRequest] {
        do {
            let sessionFile = try sessionFileURL(for: Date.now)
            guard fileManager.fileExists(atPath: sessionFile.path()) else { return [] }

            let content = try String(contentsOf: sessionFile, encoding: .utf8)
            var messages: [ChatCompletionsMessageRequest] = []

            for line in content.split(whereSeparator: \.isNewline) {
                guard let data = String(line).data(using: .utf8) else { continue }
                guard let record = try? JSONDecoder().decode(SessionLogRecord.self, from: data) else { continue }
                guard record.event == "conversation.message",
                      let role = record.role,
                      let content = record.content,
                      content.trimmedNonEmpty != nil else {
                    continue
                }

                messages.append(ChatCompletionsMessageRequest(role: role, content: content))
            }

            return messages
        } catch {
            return []
        }
    }

    func logConversationMessage(role: String, content: String) async {
        await append(
            event: "conversation.message",
            role: role,
            content: content,
            providerID: nil,
            providerName: nil,
            modelID: nil,
            requestPath: nil,
            requestBody: nil,
            responseStatus: nil,
            responseBody: nil,
            latencyMS: nil,
            error: nil
        )
    }

    func logRequest(
        providerID: String,
        providerName: String,
        modelID: String,
        path: String,
        body: String
    ) async {
        await append(
            event: "llm.request",
            role: nil,
            content: nil,
            providerID: providerID,
            providerName: providerName,
            modelID: modelID,
            requestPath: path,
            requestBody: body,
            responseStatus: nil,
            responseBody: nil,
            latencyMS: nil,
            error: nil
        )
    }

    func logResponse(
        providerID: String,
        providerName: String,
        modelID: String,
        path: String,
        status: Int,
        body: String,
        latencyMS: Int
    ) async {
        await append(
            event: "llm.response",
            role: nil,
            content: nil,
            providerID: providerID,
            providerName: providerName,
            modelID: modelID,
            requestPath: path,
            requestBody: nil,
            responseStatus: status,
            responseBody: body,
            latencyMS: latencyMS,
            error: nil
        )
    }

    func logError(
        providerID: String,
        providerName: String,
        modelID: String,
        path: String,
        message: String,
        latencyMS: Int
    ) async {
        await append(
            event: "llm.error",
            role: nil,
            content: nil,
            providerID: providerID,
            providerName: providerName,
            modelID: modelID,
            requestPath: path,
            requestBody: nil,
            responseStatus: nil,
            responseBody: nil,
            latencyMS: latencyMS,
            error: message
        )
    }

    private func append(
        event: String,
        role: String?,
        content: String?,
        providerID: String?,
        providerName: String?,
        modelID: String?,
        requestPath: String?,
        requestBody: String?,
        responseStatus: Int?,
        responseBody: String?,
        latencyMS: Int?,
        error: String?
    ) async {
        let record = SessionLogRecord(
            timestamp: Date.now.formatted(.iso8601),
            event: event,
            role: role,
            content: content,
            providerID: providerID,
            providerName: providerName,
            modelID: modelID,
            requestPath: requestPath,
            requestBody: requestBody,
            responseStatus: responseStatus,
            responseBody: responseBody,
            latencyMS: latencyMS,
            error: error
        )

        do {
            let url = try sessionFileURL(for: Date.now)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(record)

            try ensureSessionFileExists(at: url)

            let fileHandle = try FileHandle(forWritingTo: url)
            defer { try? fileHandle.close() }
            try fileHandle.seekToEnd()
            try fileHandle.write(contentsOf: data)
            try fileHandle.write(contentsOf: Data("\n".utf8))
        } catch {
            // Logging must never crash the app.
        }
    }

    private func sessionFileURL(for date: Date) throws -> URL {
        try fileManager.createDirectory(
            at: MossPaths.sessionsDirectory,
            withIntermediateDirectories: true
        )

        let dateKey = date.formatted(.iso8601.year().month().day())
        return MossPaths.sessionsDirectory.appending(path: "\(dateKey).jsonl")
    }

    private func ensureSessionFileExists(at url: URL) throws {
        if fileManager.fileExists(atPath: url.path()) == false {
            fileManager.createFile(atPath: url.path(), contents: nil)
        }
    }
}
