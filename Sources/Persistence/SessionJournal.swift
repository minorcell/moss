import Foundation
import SQLite3

actor ConversationStore {
    static let shared = ConversationStore()

    func ensureStorageReady() throws {
        try SQLitePersistence.ensureReady()
    }

    // MARK: - Write

    func saveTurn(_ turn: ConversationTurn) async {
        do {
            try SQLitePersistence.withDatabase { db in
                let stepsJSON = Self.encodeSteps(turn.steps)
                let sql = """
                INSERT INTO turns (id, goal, run_state, final_message, failure_message, steps_json, started_at, completed_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    run_state = excluded.run_state,
                    final_message = excluded.final_message,
                    failure_message = excluded.failure_message,
                    steps_json = excluded.steps_json,
                    completed_at = excluded.completed_at;
                """
                let statement = try SQLitePersistence.prepare(db: db, sql: sql)
                defer { sqlite3_finalize(statement) }

                try SQLitePersistence.bindText(turn.id.uuidString, at: 1, to: statement, db: db)
                try SQLitePersistence.bindText(turn.goal, at: 2, to: statement, db: db)
                try SQLitePersistence.bindText(turn.runState.rawValue, at: 3, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(turn.finalMessage, at: 4, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(turn.failureMessage, at: 5, to: statement, db: db)
                try SQLitePersistence.bindText(stepsJSON, at: 6, to: statement, db: db)
                try SQLitePersistence.bindText(turn.startedAt.formatted(.iso8601), at: 7, to: statement, db: db)
                try SQLitePersistence.bindOptionalText(turn.completedAt?.formatted(.iso8601), at: 8, to: statement, db: db)
                try SQLitePersistence.stepDone(statement: statement, db: db)
            }
        } catch {
            // Persistence must never crash the app.
        }
    }

    func deleteAllTurns() throws {
        try SQLitePersistence.withDatabase { db in
            try SQLitePersistence.execute(db: db, sql: "DELETE FROM turns;")
        }
    }

    // MARK: - Read

    nonisolated func loadRecentTurns(limit: Int = 24, excludingID: UUID? = nil) -> [ConversationTurn] {
        do {
            return try SQLitePersistence.withDatabase { db in
                let sql: String
                if excludingID != nil {
                    sql = """
                    SELECT id, goal, run_state, final_message, failure_message, steps_json, started_at, completed_at
                    FROM turns WHERE id != ?
                    ORDER BY started_at DESC LIMIT ?;
                    """
                } else {
                    sql = """
                    SELECT id, goal, run_state, final_message, failure_message, steps_json, started_at, completed_at
                    FROM turns
                    ORDER BY started_at DESC LIMIT ?;
                    """
                }

                let statement = try SQLitePersistence.prepare(db: db, sql: sql)
                defer { sqlite3_finalize(statement) }

                if let excludingID {
                    try SQLitePersistence.bindText(excludingID.uuidString, at: 1, to: statement, db: db)
                    try SQLitePersistence.bindInt(limit, at: 2, to: statement, db: db)
                } else {
                    try SQLitePersistence.bindInt(limit, at: 1, to: statement, db: db)
                }

                var turns: [ConversationTurn] = []
                while true {
                    let result = sqlite3_step(statement)
                    if result == SQLITE_DONE { break }
                    guard result == SQLITE_ROW else {
                        throw SQLitePersistenceError.step(SQLitePersistence.databaseErrorMessage(db))
                    }
                    if let turn = Self.parseTurn(from: statement) {
                        turns.append(turn)
                    }
                }

                return turns.reversed()
            }
        } catch {
            return []
        }
    }

    // MARK: - Helpers

    private static func parseTurn(from statement: OpaquePointer) -> ConversationTurn? {
        let idString = SQLitePersistence.requiredText(from: statement, at: 0)
        guard let id = UUID(uuidString: idString) else { return nil }

        let goal = SQLitePersistence.requiredText(from: statement, at: 1)
        let runStateRaw = SQLitePersistence.requiredText(from: statement, at: 2)
        let finalMessage = SQLitePersistence.optionalText(from: statement, at: 3)
        let failureMessage = SQLitePersistence.optionalText(from: statement, at: 4)
        let stepsJSON = SQLitePersistence.requiredText(from: statement, at: 5)
        let startedAtText = SQLitePersistence.requiredText(from: statement, at: 6)
        let completedAtText = SQLitePersistence.optionalText(from: statement, at: 7)

        let runState = AgentRunState(rawValue: runStateRaw) ?? .failed
        let steps = decodeSteps(stepsJSON)
        let startedAt = (try? Date(startedAtText, strategy: .iso8601)) ?? .now
        let completedAt = completedAtText.flatMap { try? Date($0, strategy: .iso8601) }

        return ConversationTurn(
            id: id,
            goal: goal,
            startedAt: startedAt,
            completedAt: completedAt,
            runState: runState,
            finalMessage: finalMessage,
            failureMessage: failureMessage,
            steps: steps
        )
    }

    private static func encodeSteps(_ steps: [AgentStepRecord]) -> String {
        guard let data = try? JSONEncoder().encode(steps),
              let text = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return text
    }

    private static func decodeSteps(_ json: String) -> [AgentStepRecord] {
        guard let data = json.data(using: .utf8),
              let steps = try? JSONDecoder().decode([AgentStepRecord].self, from: data) else {
            return []
        }
        return steps
    }
}
