import Foundation
import SQLite3

struct SQLiteConfigurationStore {
    func loadOrCreate() throws -> MossConfiguration {
        try SQLitePersistence.withDatabase { db in
            if let configuration = try loadConfiguration(from: db) {
                return configuration
            }

            let fallback = MossConfiguration.default
            try save(fallback, in: db)
            return fallback
        }
    }

    func save(_ configuration: MossConfiguration) throws {
        try SQLitePersistence.withDatabase { db in
            try save(configuration, in: db)
        }
    }

    private func loadConfiguration(from db: OpaquePointer) throws -> MossConfiguration? {
        let providers = try loadProviders(from: db)
        guard !providers.isEmpty else { return nil }

        let sql = """
        SELECT compact_status,
               compact_side_width,
               compact_show_leading_logo,
               compact_show_status_icon,
               keyboard_trigger_mode,
               keyboard_trigger_timing,
               agent_max_steps,
               agent_step_timeout_seconds,
               agent_approval_policy,
               voice_speak_enabled,
               voice_speak_rate,
               session_memory_minutes
        FROM settings
        WHERE id = 1
        LIMIT 1;
        """

        let statement = try SQLitePersistence.prepare(db: db, sql: sql)
        defer { sqlite3_finalize(statement) }

        let stepResult = sqlite3_step(statement)
        if stepResult == SQLITE_DONE {
            return nil
        }

        guard stepResult == SQLITE_ROW else {
            throw SQLitePersistenceError.step(SQLitePersistence.databaseErrorMessage(db))
        }

        let compactStatusRaw = try SQLitePersistence.requiredText(from: statement, at: 0, db: db)
        let compactSideWidth = CompactNotchLayout.clampedSideWidth(sqlite3_column_double(statement, 1))
        let compactShowLeadingLogo = sqlite3_column_int(statement, 2) != 0
        let compactShowStatusIcon = sqlite3_column_int(statement, 3) != 0
        let keyboardTriggerModeRaw = try SQLitePersistence.requiredText(from: statement, at: 4, db: db)
        let keyboardTriggerTimingRaw = try SQLitePersistence.requiredText(from: statement, at: 5, db: db)
        let agentMaxSteps = Int(sqlite3_column_int64(statement, 6))
        let agentStepTimeoutSeconds = Int(sqlite3_column_int64(statement, 7))
        let agentApprovalPolicyRaw = try SQLitePersistence.requiredText(from: statement, at: 8, db: db)
        let voiceSpeakEnabled = sqlite3_column_int(statement, 9) != 0
        let voiceSpeakRate = sqlite3_column_double(statement, 10)
        let sessionMemoryMinutes = Int(sqlite3_column_int64(statement, 11))

        return MossConfiguration(
            providers: providers,
            compactStatus: CompactSystemStatusOption(rawValue: compactStatusRaw) ?? .defaultOption,
            compactSideWidth: compactSideWidth,
            compactShowLeadingLogo: compactShowLeadingLogo,
            compactShowStatusIcon: compactShowStatusIcon,
            keyboardTriggerMode: KeyboardTriggerMode(rawValue: keyboardTriggerModeRaw) ?? .defaultOption,
            keyboardTriggerTiming: KeyboardTriggerTiming(rawValue: keyboardTriggerTimingRaw) ?? .defaultOption,
            agentMaxSteps: max(1, agentMaxSteps),
            agentStepTimeoutSeconds: max(10, agentStepTimeoutSeconds),
            agentApprovalPolicy: AgentApprovalPolicy(rawValue: agentApprovalPolicyRaw) ?? .requireForAnySideEffect,
            voiceSpeakEnabled: voiceSpeakEnabled,
            voiceSpeakRate: max(0.1, min(1.0, voiceSpeakRate)),
            sessionMemoryMinutes: max(1, min(60, sessionMemoryMinutes))
        )
    }

    private func loadProviders(from db: OpaquePointer) throws -> [String: ProviderConfiguration] {
        let sql = """
        SELECT id, name, base_url, env_api_key, model_id, is_current
        FROM providers
        ORDER BY id ASC;
        """
        let statement = try SQLitePersistence.prepare(db: db, sql: sql)
        defer { sqlite3_finalize(statement) }

        var providers: [String: ProviderConfiguration] = [:]

        while true {
            let stepResult = sqlite3_step(statement)
            if stepResult == SQLITE_DONE {
                break
            }

            guard stepResult == SQLITE_ROW else {
                throw SQLitePersistenceError.step(SQLitePersistence.databaseErrorMessage(db))
            }

            let id = try SQLitePersistence.requiredText(from: statement, at: 0, db: db)
            let name = try SQLitePersistence.requiredText(from: statement, at: 1, db: db)
            let baseURL = try SQLitePersistence.requiredText(from: statement, at: 2, db: db)
            let envAPIKey = try SQLitePersistence.requiredText(from: statement, at: 3, db: db)
            let modelID = try SQLitePersistence.requiredText(from: statement, at: 4, db: db)
            let isCurrent = sqlite3_column_int(statement, 5) != 0

            guard id.trimmedNonEmpty != nil,
                  name.trimmedNonEmpty != nil,
                  baseURL.trimmedNonEmpty != nil,
                  envAPIKey.trimmedNonEmpty != nil,
                  modelID.trimmedNonEmpty != nil else {
                continue
            }

            providers[id] = ProviderConfiguration(
                id: id,
                name: name,
                baseURL: baseURL,
                envAPIKey: envAPIKey,
                modelID: modelID,
                isCurrent: isCurrent
            )
        }

        return providers
    }

    private func save(_ configuration: MossConfiguration, in db: OpaquePointer) throws {
        try SQLitePersistence.beginTransaction(db: db)
        do {
            try SQLitePersistence.execute(db: db, sql: "DELETE FROM providers;")
            try insertProviders(configuration.providers, in: db)
            try upsertSettings(configuration, in: db)
            try SQLitePersistence.commitTransaction(db: db)
        } catch {
            let transactionError = error
            do {
                try SQLitePersistence.rollbackTransaction(db: db)
            } catch let rollbackError {
                throw SQLitePersistenceError.execute(
                    "Transaction failed (\(transactionError.localizedDescription)) and rollback failed (\(rollbackError.localizedDescription))"
                )
            }
            throw transactionError
        }
    }

    private func insertProviders(_ providers: [String: ProviderConfiguration], in db: OpaquePointer) throws {
        let sql = """
        INSERT INTO providers (id, name, base_url, env_api_key, model_id, is_current)
        VALUES (?, ?, ?, ?, ?, ?);
        """
        let statement = try SQLitePersistence.prepare(db: db, sql: sql)
        defer { sqlite3_finalize(statement) }

        for providerID in providers.keys.sorted() {
            guard let provider = providers[providerID] else { continue }

            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)

            try SQLitePersistence.bindText(provider.id, at: 1, to: statement, db: db)
            try SQLitePersistence.bindText(provider.name, at: 2, to: statement, db: db)
            try SQLitePersistence.bindText(provider.baseURL, at: 3, to: statement, db: db)
            try SQLitePersistence.bindText(provider.envAPIKey, at: 4, to: statement, db: db)
            try SQLitePersistence.bindText(provider.modelID, at: 5, to: statement, db: db)
            try SQLitePersistence.bindInt(provider.isCurrent ? 1 : 0, at: 6, to: statement, db: db)
            try SQLitePersistence.stepDone(statement: statement, db: db)
        }
    }

    private func upsertSettings(_ configuration: MossConfiguration, in db: OpaquePointer) throws {
        let sql = """
        INSERT INTO settings (
            id,
            compact_status,
            compact_side_width,
            compact_show_leading_logo,
            compact_show_status_icon,
            keyboard_trigger_mode,
            keyboard_trigger_timing,
            agent_max_steps,
            agent_step_timeout_seconds,
            agent_approval_policy,
            voice_speak_enabled,
            voice_speak_rate,
            session_memory_minutes,
            updated_at
        )
        VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            compact_status = excluded.compact_status,
            compact_side_width = excluded.compact_side_width,
            compact_show_leading_logo = excluded.compact_show_leading_logo,
            compact_show_status_icon = excluded.compact_show_status_icon,
            keyboard_trigger_mode = excluded.keyboard_trigger_mode,
            keyboard_trigger_timing = excluded.keyboard_trigger_timing,
            agent_max_steps = excluded.agent_max_steps,
            agent_step_timeout_seconds = excluded.agent_step_timeout_seconds,
            agent_approval_policy = excluded.agent_approval_policy,
            voice_speak_enabled = excluded.voice_speak_enabled,
            voice_speak_rate = excluded.voice_speak_rate,
            session_memory_minutes = excluded.session_memory_minutes,
            updated_at = excluded.updated_at;
        """

        let statement = try SQLitePersistence.prepare(db: db, sql: sql)
        defer { sqlite3_finalize(statement) }

        try SQLitePersistence.bindText(configuration.compactStatus.rawValue, at: 1, to: statement, db: db)
        try SQLitePersistence.bindDouble(configuration.compactSideWidth, at: 2, to: statement, db: db)
        try SQLitePersistence.bindInt(configuration.compactShowLeadingLogo ? 1 : 0, at: 3, to: statement, db: db)
        try SQLitePersistence.bindInt(configuration.compactShowStatusIcon ? 1 : 0, at: 4, to: statement, db: db)
        try SQLitePersistence.bindText(configuration.keyboardTriggerMode.rawValue, at: 5, to: statement, db: db)
        try SQLitePersistence.bindText(configuration.keyboardTriggerTiming.rawValue, at: 6, to: statement, db: db)
        try SQLitePersistence.bindInt(configuration.agentMaxSteps, at: 7, to: statement, db: db)
        try SQLitePersistence.bindInt(configuration.agentStepTimeoutSeconds, at: 8, to: statement, db: db)
        try SQLitePersistence.bindText(configuration.agentApprovalPolicy.rawValue, at: 9, to: statement, db: db)
        try SQLitePersistence.bindInt(configuration.voiceSpeakEnabled ? 1 : 0, at: 10, to: statement, db: db)
        try SQLitePersistence.bindDouble(configuration.voiceSpeakRate, at: 11, to: statement, db: db)
        try SQLitePersistence.bindInt(max(1, min(60, configuration.sessionMemoryMinutes)), at: 12, to: statement, db: db)
        try SQLitePersistence.bindText(Date.now.formatted(.iso8601), at: 13, to: statement, db: db)
        try SQLitePersistence.stepDone(statement: statement, db: db)
    }
}
