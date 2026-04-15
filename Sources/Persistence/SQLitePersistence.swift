import Foundation
import SQLite3

private let sqliteTransientDestructor = unsafeBitCast(
    -1,
    to: sqlite3_destructor_type.self
)

enum SQLitePersistenceError: LocalizedError {
    case openDatabase(String)
    case execute(String)
    case prepare(String)
    case step(String)
    case bind(String)
    case requiredTextMissingColumn(Int32)
    case transactionRollback(transaction: any Error, rollback: any Error)

    var errorDescription: String? {
        switch self {
        case .openDatabase(let message):
            return "SQLite open error: \(message)"
        case .execute(let message):
            return "SQLite execution error: \(message)"
        case .prepare(let message):
            return "SQLite prepare error: \(message)"
        case .step(let message):
            return "SQLite step error: \(message)"
        case .bind(let message):
            return "SQLite bind error: \(message)"
        case .requiredTextMissingColumn(let index):
            return "SQLite query result column \(index) returned NULL when a non-null text value was required"
        case .transactionRollback(let transaction, let rollback):
            return "SQLite transaction failed (\(transaction.localizedDescription)); rollback also failed (\(rollback.localizedDescription))"
        }
    }
}

enum SQLitePersistence {
    static func withDatabase<T>(_ operation: (OpaquePointer) throws -> T) throws -> T {
        try FileManager.default.createDirectory(
            at: MossPaths.rootDirectory,
            withIntermediateDirectories: true
        )

        var database: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX

        guard sqlite3_open_v2(MossPaths.databaseFile.path(), &database, flags, nil) == SQLITE_OK,
              let database else {
            let message = databaseErrorMessage(database)
            if let database {
                sqlite3_close(database)
            }
            throw SQLitePersistenceError.openDatabase(message)
        }

        defer {
            sqlite3_close(database)
        }

        try execute(db: database, sql: "PRAGMA journal_mode = WAL;")
        try execute(db: database, sql: "PRAGMA foreign_keys = ON;")
        try ensureSchema(db: database)
        return try operation(database)
    }

    static func ensureReady() throws {
        _ = try withDatabase { _ in
            true
        }
    }

    static func execute(db: OpaquePointer, sql: String) throws {
        var errorPointer: UnsafeMutablePointer<CChar>?
        defer {
            if let errorPointer {
                sqlite3_free(errorPointer)
            }
        }

        guard sqlite3_exec(db, sql, nil, nil, &errorPointer) == SQLITE_OK else {
            if let errorPointer {
                let message = String(cString: errorPointer)
                throw SQLitePersistenceError.execute(message)
            }
            throw SQLitePersistenceError.execute(databaseErrorMessage(db))
        }
    }

    static func beginTransaction(db: OpaquePointer) throws {
        try execute(db: db, sql: "BEGIN IMMEDIATE TRANSACTION;")
    }

    static func commitTransaction(db: OpaquePointer) throws {
        try execute(db: db, sql: "COMMIT;")
    }

    static func rollbackTransaction(db: OpaquePointer) throws {
        try execute(db: db, sql: "ROLLBACK;")
    }

    static func prepare(db: OpaquePointer, sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            throw SQLitePersistenceError.prepare(databaseErrorMessage(db))
        }
        return statement
    }

    static func stepDone(statement: OpaquePointer, db: OpaquePointer) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw SQLitePersistenceError.step(databaseErrorMessage(db))
        }
    }

    static func bindText(_ value: String, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws {
        guard sqlite3_bind_text(statement, index, value, -1, sqliteTransientDestructor) == SQLITE_OK else {
            throw SQLitePersistenceError.bind(databaseErrorMessage(db))
        }
    }

    static func bindOptionalText(_ value: String?, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws {
        if let value {
            try bindText(value, at: index, to: statement, db: db)
        } else {
            guard sqlite3_bind_null(statement, index) == SQLITE_OK else {
                throw SQLitePersistenceError.bind(databaseErrorMessage(db))
            }
        }
    }

    static func bindInt(_ value: Int, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws {
        guard sqlite3_bind_int64(statement, index, sqlite3_int64(value)) == SQLITE_OK else {
            throw SQLitePersistenceError.bind(databaseErrorMessage(db))
        }
    }

    static func bindOptionalInt(_ value: Int?, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws {
        if let value {
            try bindInt(value, at: index, to: statement, db: db)
        } else {
            guard sqlite3_bind_null(statement, index) == SQLITE_OK else {
                throw SQLitePersistenceError.bind(databaseErrorMessage(db))
            }
        }
    }

    static func bindDouble(_ value: Double, at index: Int32, to statement: OpaquePointer, db: OpaquePointer) throws {
        guard sqlite3_bind_double(statement, index, value) == SQLITE_OK else {
            throw SQLitePersistenceError.bind(databaseErrorMessage(db))
        }
    }

    static func optionalText(from statement: OpaquePointer, at index: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, index) else {
            return nil
        }
        return String(cString: pointer)
    }

    static func requiredText(from statement: OpaquePointer, at index: Int32, db: OpaquePointer) throws -> String {
        guard let value = optionalText(from: statement, at: index) else {
            throw SQLitePersistenceError.requiredTextMissingColumn(index)
        }
        return value
    }

    static func databaseErrorMessage(_ db: OpaquePointer?) -> String {
        guard let db, let errorPointer = sqlite3_errmsg(db) else {
            return "Unknown SQLite error"
        }
        return String(cString: errorPointer)
    }

    private static func ensureSchema(db: OpaquePointer) throws {
        // Run migrations before creating tables so renames happen first
        try migrateSchema(db: db)

        let statements = [
            """
            CREATE TABLE IF NOT EXISTS providers (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                base_url TEXT NOT NULL,
                env_api_key TEXT NOT NULL,
                model_id TEXT NOT NULL,
                is_current INTEGER NOT NULL DEFAULT 0
            );
            """,
            """
            CREATE TABLE IF NOT EXISTS settings (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                compact_status TEXT NOT NULL,
                compact_side_width REAL NOT NULL,
                compact_show_leading_logo INTEGER NOT NULL,
                compact_show_status_icon INTEGER NOT NULL,
                keyboard_trigger_mode TEXT NOT NULL DEFAULT 'function_key',
                keyboard_trigger_timing TEXT NOT NULL DEFAULT 'default',
                agent_max_steps INTEGER NOT NULL DEFAULT 6,
                agent_step_timeout_seconds INTEGER NOT NULL DEFAULT 40,
                agent_approval_policy TEXT NOT NULL DEFAULT 'requireForAnySideEffect',
                updated_at TEXT NOT NULL
            );
            """,
            """
            CREATE TABLE IF NOT EXISTS turns (
                id TEXT PRIMARY KEY,
                session_id TEXT NOT NULL DEFAULT '',
                goal TEXT NOT NULL,
                run_state TEXT NOT NULL DEFAULT 'idle',
                final_message TEXT,
                failure_message TEXT,
                steps_json TEXT NOT NULL DEFAULT '[]',
                started_at TEXT NOT NULL,
                completed_at TEXT
            );
            """,
            """
            CREATE TABLE IF NOT EXISTS sessions (
                id TEXT PRIMARY KEY,
                started_at TEXT NOT NULL,
                last_activity_at TEXT NOT NULL
            );
            """,
            "CREATE INDEX IF NOT EXISTS idx_turns_started_at ON turns(started_at DESC);",
            "CREATE INDEX IF NOT EXISTS idx_turns_session_id ON turns(session_id, started_at DESC);",
            "CREATE INDEX IF NOT EXISTS idx_sessions_last_activity_at ON sessions(last_activity_at DESC);"
        ]

        for statement in statements {
            try execute(db: db, sql: statement)
        }

        try ensureSettingsColumns(db: db)
        try ensureTurnsColumns(db: db)
        try ensureColumnExists(db: db, table: "providers", column: "is_current", definition: "INTEGER NOT NULL DEFAULT 0")
        try backfillSessionsFromTurns(db: db)
    }

    private static func migrateSchema(db: OpaquePointer) throws {
        // Rename configuration → settings (preserves user data)
        if try tableExists(db: db, name: "configuration") && !tableExists(db: db, name: "settings") {
            try execute(db: db, sql: "ALTER TABLE configuration RENAME TO settings;")
            // Migrate current_provider_id → providers.is_current
            try execute(db: db, sql: """
                UPDATE providers SET is_current = 1
                WHERE id = (SELECT current_provider_id FROM settings WHERE id = 1 LIMIT 1);
                """)
        }

        // Migrate default approval policy to allow
        if try tableExists(db: db, name: "settings") {
            try execute(db: db, sql: """
                UPDATE settings SET agent_approval_policy = 'allow'
                WHERE agent_approval_policy = 'requireForAnySideEffect';
                """)
        }

        // Drop obsolete tables
        for table in ["session_events", "agent_tasks", "agent_steps", "tool_invocations", "approvals"] {
            try execute(db: db, sql: "DROP TABLE IF EXISTS \(table);")
        }
    }

    private static func ensureSettingsColumns(db: OpaquePointer) throws {
        let columns: [(String, String)] = [
            ("keyboard_trigger_mode", "TEXT NOT NULL DEFAULT 'function_key'"),
            ("keyboard_trigger_timing", "TEXT NOT NULL DEFAULT 'default'"),
            ("agent_max_steps", "INTEGER NOT NULL DEFAULT 6"),
            ("agent_step_timeout_seconds", "INTEGER NOT NULL DEFAULT 40"),
            ("agent_approval_policy", "TEXT NOT NULL DEFAULT 'requireForAnySideEffect'"),
            ("voice_speak_enabled", "INTEGER NOT NULL DEFAULT 0"),
            ("voice_speak_rate", "REAL NOT NULL DEFAULT 0.5"),
            ("voice_identifier", "TEXT NOT NULL DEFAULT ''"),
            ("voice_pitch", "REAL NOT NULL DEFAULT 1.0"),
            ("voice_volume", "REAL NOT NULL DEFAULT 1.0"),
            ("session_memory_minutes", "INTEGER NOT NULL DEFAULT 7")
        ]
        for (column, definition) in columns {
            try ensureColumnExists(db: db, table: "settings", column: column, definition: definition)
        }
    }

    private static func ensureTurnsColumns(db: OpaquePointer) throws {
        try ensureColumnExists(
            db: db,
            table: "turns",
            column: "session_id",
            definition: "TEXT NOT NULL DEFAULT ''"
        )
    }

    private static func backfillSessionsFromTurns(db: OpaquePointer) throws {
        try execute(
            db: db,
            sql: """
            INSERT OR IGNORE INTO sessions (id, started_at, last_activity_at)
            SELECT id,
                   started_at,
                   COALESCE(completed_at, started_at)
            FROM turns
            WHERE session_id IS NULL OR session_id = '';
            """
        )

        try execute(
            db: db,
            sql: """
            UPDATE turns
            SET session_id = id
            WHERE session_id IS NULL OR session_id = '';
            """
        )

        try execute(
            db: db,
            sql: """
            INSERT OR IGNORE INTO sessions (id, started_at, last_activity_at)
            SELECT turns.session_id,
                   MIN(turns.started_at),
                   MAX(COALESCE(turns.completed_at, turns.started_at))
            FROM turns
            WHERE turns.session_id IS NOT NULL AND turns.session_id != ''
            GROUP BY turns.session_id;
            """
        )

        try execute(
            db: db,
            sql: """
            UPDATE sessions
            SET last_activity_at = COALESCE(
                (
                    SELECT MAX(COALESCE(turns.completed_at, turns.started_at))
                    FROM turns
                    WHERE turns.session_id = sessions.id
                ),
                sessions.last_activity_at
            );
            """
        )
    }

    private static func tableExists(db: OpaquePointer, name: String) throws -> Bool {
        let statement = try prepare(db: db, sql: "SELECT name FROM sqlite_master WHERE type='table' AND name=?;")
        defer { sqlite3_finalize(statement) }
        try bindText(name, at: 1, to: statement, db: db)
        let result = sqlite3_step(statement)
        if result == SQLITE_ROW { return true }
        if result == SQLITE_DONE { return false }
        throw SQLitePersistenceError.step(databaseErrorMessage(db))
    }

    private static func ensureColumnExists(
        db: OpaquePointer,
        table: String,
        column: String,
        definition: String
    ) throws {
        guard !(try tableHasColumn(db: db, table: table, column: column)) else {
            return
        }

        try execute(
            db: db,
            sql: "ALTER TABLE \(table) ADD COLUMN \(column) \(definition);"
        )
    }

    private static func tableHasColumn(
        db: OpaquePointer,
        table: String,
        column: String
    ) throws -> Bool {
        let statement = try prepare(db: db, sql: "PRAGMA table_info(\(table));")
        defer { sqlite3_finalize(statement) }

        while true {
            let stepResult = sqlite3_step(statement)
            if stepResult == SQLITE_DONE {
                return false
            }

            guard stepResult == SQLITE_ROW else {
                throw SQLitePersistenceError.step(databaseErrorMessage(db))
            }

            let name = try requiredText(from: statement, at: 1, db: db)
            if name == column {
                return true
            }
        }
    }
}
