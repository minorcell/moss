import Foundation
import OSLog
import SQLite3

actor ConversationStore {
    static let shared = ConversationStore()
    private static let logger = Logger(subsystem: "com.minorcell.moss", category: "persistence")

    func ensureStorageReady() throws {
        try SQLitePersistence.ensureReady()
    }

    // MARK: - Write

    func saveTurn(_ turn: ConversationTurn) async {
        do {
            try SQLitePersistence.withDatabase { db in
                let startedAtText = turn.startedAt.formatted(.iso8601)
                let lastActivityAtText = (turn.completedAt ?? turn.startedAt).formatted(.iso8601)
                let stepsJSON = Self.encodeSteps(turn.steps)
                let sessionUpsertSQL = """
                INSERT INTO sessions (id, started_at, last_activity_at)
                VALUES (?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    started_at = MIN(sessions.started_at, excluded.started_at),
                    last_activity_at = MAX(sessions.last_activity_at, excluded.last_activity_at);
                """
                let sessionStatement = try SQLitePersistence.prepare(db: db, sql: sessionUpsertSQL)
                defer { sqlite3_finalize(sessionStatement) }

                try SQLitePersistence.bindText(turn.sessionID.uuidString, at: 1, to: sessionStatement, db: db)
                try SQLitePersistence.bindText(startedAtText, at: 2, to: sessionStatement, db: db)
                try SQLitePersistence.bindText(lastActivityAtText, at: 3, to: sessionStatement, db: db)
                try SQLitePersistence.stepDone(statement: sessionStatement, db: db)

                let turnUpsertSQL = """
                INSERT INTO turns (id, session_id, goal, run_state, final_message, failure_message, steps_json, started_at, completed_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    session_id = excluded.session_id,
                    run_state = excluded.run_state,
                    final_message = excluded.final_message,
                    failure_message = excluded.failure_message,
                    steps_json = excluded.steps_json,
                    completed_at = excluded.completed_at;
                """
                let turnStatement = try SQLitePersistence.prepare(db: db, sql: turnUpsertSQL)
                defer { sqlite3_finalize(turnStatement) }

                try SQLitePersistence.bindText(turn.id.uuidString, at: 1, to: turnStatement, db: db)
                try SQLitePersistence.bindText(turn.sessionID.uuidString, at: 2, to: turnStatement, db: db)
                try SQLitePersistence.bindText(turn.goal, at: 3, to: turnStatement, db: db)
                try SQLitePersistence.bindText(turn.runState.rawValue, at: 4, to: turnStatement, db: db)
                try SQLitePersistence.bindOptionalText(turn.finalMessage, at: 5, to: turnStatement, db: db)
                try SQLitePersistence.bindOptionalText(turn.failureMessage, at: 6, to: turnStatement, db: db)
                try SQLitePersistence.bindText(stepsJSON, at: 7, to: turnStatement, db: db)
                try SQLitePersistence.bindText(startedAtText, at: 8, to: turnStatement, db: db)
                try SQLitePersistence.bindOptionalText(turn.completedAt?.formatted(.iso8601), at: 9, to: turnStatement, db: db)
                try SQLitePersistence.stepDone(statement: turnStatement, db: db)
            }
        } catch {
            Self.reportNonFatalPersistenceError(context: "saveTurn", error: error)
        }
    }

    func deleteAllSessions() throws {
        try SQLitePersistence.withDatabase { db in
            try SQLitePersistence.execute(db: db, sql: "DELETE FROM turns;")
            try SQLitePersistence.execute(db: db, sql: "DELETE FROM sessions;")
        }
    }

    // MARK: - Read

    func loadRecentSessions(limit: Int = 24) async -> [ConversationSessionSummary] {
        do {
            return try SQLitePersistence.withDatabase { db in
                let sql = """
                SELECT sessions.id,
                       sessions.last_activity_at,
                       COUNT(turns.id) AS turn_count,
                       COALESCE(
                           (
                               SELECT turns_latest.goal
                               FROM turns AS turns_latest
                               WHERE turns_latest.session_id = sessions.id
                               ORDER BY turns_latest.started_at DESC
                               LIMIT 1
                           ),
                           ''
                       ) AS latest_goal
                FROM sessions
                LEFT JOIN turns ON turns.session_id = sessions.id
                GROUP BY sessions.id, sessions.last_activity_at
                ORDER BY sessions.last_activity_at DESC
                LIMIT ?;
                """

                let statement = try SQLitePersistence.prepare(db: db, sql: sql)
                defer { sqlite3_finalize(statement) }
                try SQLitePersistence.bindInt(limit, at: 1, to: statement, db: db)

                var sessions: [ConversationSessionSummary] = []
                while true {
                    let result = sqlite3_step(statement)
                    if result == SQLITE_DONE {
                        break
                    }

                    guard result == SQLITE_ROW else {
                        throw SQLitePersistenceError.step(SQLitePersistence.databaseErrorMessage(db))
                    }

                    if let session = try Self.parseSessionSummary(from: statement, db: db) {
                        sessions.append(session)
                    }
                }

                return sessions
            }
        } catch {
            Self.reportNonFatalPersistenceError(context: "loadRecentSessions", error: error)
            return []
        }
    }

    // MARK: - Helpers

    private static func parseSessionSummary(from statement: OpaquePointer, db: OpaquePointer) throws -> ConversationSessionSummary? {
        let idText = try SQLitePersistence.requiredText(from: statement, at: 0, db: db)
        guard let id = UUID(uuidString: idText) else {
            return nil
        }

        let lastActivityAtText = try SQLitePersistence.requiredText(from: statement, at: 1, db: db)
        let turnCount = Int(sqlite3_column_int64(statement, 2))
        let latestGoal = try SQLitePersistence.requiredText(from: statement, at: 3, db: db)

        let lastActivityAt = (try? Date(lastActivityAtText, strategy: .iso8601)) ?? .now

        return ConversationSessionSummary(
            id: id,
            lastActivityAt: lastActivityAt,
            turnCount: max(0, turnCount),
            latestGoal: latestGoal
        )
    }

    private static func encodeSteps(_ steps: [AgentStepRecord]) -> String {
        guard let data = try? JSONEncoder().encode(steps),
              let text = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return text
    }

    private nonisolated static func reportNonFatalPersistenceError(context: String, error: Error) {
        let message = "Persistence \(context) failed: \(error.localizedDescription)"
        logger.error("\(message, privacy: .public)")
        assertionFailure(message)
    }

}
