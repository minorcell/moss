import Foundation
import SQLite3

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

struct SessionDaySummary: Identifiable, Hashable, Sendable {
    let dayKey: String
    let eventCount: Int
    let lastEventAt: Date?

    var id: String {
        dayKey
    }
}

actor SessionJournal {
    static let shared = SessionJournal()

    func ensureStorageReady() throws {
        try SQLitePersistence.ensureReady()
    }

    func loadConversationMessages() -> [ChatCompletionsMessageRequest] {
        do {
            return try SQLitePersistence.withDatabase { db in
                let sql = """
                SELECT role, content
                FROM session_events
                WHERE day_key = ?
                  AND event = 'conversation.message'
                ORDER BY id ASC;
                """

                let statement = try SQLitePersistence.prepare(db: db, sql: sql)
                defer { sqlite3_finalize(statement) }

                try SQLitePersistence.bindText(Self.dayKey(for: .now), at: 1, to: statement, db: db)

                var messages: [ChatCompletionsMessageRequest] = []

                while true {
                    let stepResult = sqlite3_step(statement)
                    if stepResult == SQLITE_DONE {
                        break
                    }

                    guard stepResult == SQLITE_ROW else {
                        throw SQLitePersistenceError.step(SQLitePersistence.databaseErrorMessage(db))
                    }

                    let role = SQLitePersistence.requiredText(from: statement, at: 0)
                    let content = SQLitePersistence.requiredText(from: statement, at: 1)
                    guard content.trimmedNonEmpty != nil else { continue }
                    messages.append(ChatCompletionsMessageRequest(role: role, content: content))
                }

                return messages
            }
        } catch {
            return []
        }
    }

    func loadSessionDaySummaries() throws -> [SessionDaySummary] {
        try SQLitePersistence.withDatabase { db in
            let sql = """
            SELECT day_key, COUNT(*), MAX(timestamp)
            FROM session_events
            GROUP BY day_key
            ORDER BY day_key DESC;
            """
            let statement = try SQLitePersistence.prepare(db: db, sql: sql)
            defer { sqlite3_finalize(statement) }

            var summaries: [SessionDaySummary] = []

            while true {
                let stepResult = sqlite3_step(statement)
                if stepResult == SQLITE_DONE {
                    break
                }

                guard stepResult == SQLITE_ROW else {
                    throw SQLitePersistenceError.step(SQLitePersistence.databaseErrorMessage(db))
                }

                let dayKey = SQLitePersistence.requiredText(from: statement, at: 0)
                let eventCount = Int(sqlite3_column_int64(statement, 1))
                let lastTimestamp = SQLitePersistence.optionalText(from: statement, at: 2)
                let lastEventAt = Self.date(from: lastTimestamp)

                summaries.append(
                    SessionDaySummary(
                        dayKey: dayKey,
                        eventCount: eventCount,
                        lastEventAt: lastEventAt
                    )
                )
            }

            return summaries
        }
    }

    func deleteSessionDay(_ dayKey: String) throws {
        try SQLitePersistence.withDatabase { db in
            let sql = "DELETE FROM session_events WHERE day_key = ?;"
            let statement = try SQLitePersistence.prepare(db: db, sql: sql)
            defer { sqlite3_finalize(statement) }

            try SQLitePersistence.bindText(dayKey, at: 1, to: statement, db: db)
            try SQLitePersistence.stepDone(statement: statement, db: db)
        }
    }

    func deleteAllSessions() throws {
        try SQLitePersistence.withDatabase { db in
            try SQLitePersistence.execute(db: db, sql: "DELETE FROM session_events;")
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
            try SQLitePersistence.withDatabase { db in
                let sql = """
                INSERT INTO session_events (
                    timestamp,
                    day_key,
                    event,
                    role,
                    content,
                    provider_id,
                    provider_name,
                    model_id,
                    request_path,
                    request_body,
                    response_status,
                    response_body,
                    latency_ms,
                    error_message
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
                """

                let statement = try SQLitePersistence.prepare(db: db, sql: sql)
                defer { sqlite3_finalize(statement) }

                try SQLitePersistence.bindText(record.timestamp, at: 1, to: statement, db: db)
                try SQLitePersistence.bindText(Self.dayKey(for: .now), at: 2, to: statement, db: db)
                try SQLitePersistence.bindText(record.event, at: 3, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(record.role, at: 4, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(record.content, at: 5, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(record.providerID, at: 6, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(record.providerName, at: 7, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(record.modelID, at: 8, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(record.requestPath, at: 9, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(record.requestBody, at: 10, to: statement, db: db)
                try SQLitePersistence.bindOptionalInt(record.responseStatus, at: 11, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(record.responseBody, at: 12, to: statement, db: db)
                try SQLitePersistence.bindOptionalInt(record.latencyMS, at: 13, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(record.error, at: 14, to: statement, db: db)
                try SQLitePersistence.stepDone(statement: statement, db: db)
            }
        } catch {
            // Logging must never crash the app.
        }
    }

    private static func dayKey(for date: Date) -> String {
        date.formatted(.iso8601.year().month().day())
    }

    private static func date(from timestamp: String?) -> Date? {
        guard let timestamp else {
            return nil
        }

        return try? Date(timestamp, strategy: .iso8601)
    }
}
