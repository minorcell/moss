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
        guard providers.isEmpty == false else { return nil }

        let sql = """
        SELECT current_provider_id,
               compact_status,
               compact_side_width,
               compact_show_leading_logo,
               compact_show_status_icon,
               keyboard_trigger_mode,
               keyboard_trigger_timing
        FROM configuration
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

        let currentProviderID = SQLitePersistence.requiredText(from: statement, at: 0)
        guard providers[currentProviderID] != nil else {
            return nil
        }

        let compactStatusRaw = SQLitePersistence.requiredText(from: statement, at: 1)
        let compactSideWidth = CompactNotchLayout.clampedSideWidth(sqlite3_column_double(statement, 2))
        let compactShowLeadingLogo = sqlite3_column_int(statement, 3) != 0
        let compactShowStatusIcon = sqlite3_column_int(statement, 4) != 0
        let keyboardTriggerModeRaw = SQLitePersistence.requiredText(from: statement, at: 5)
        let keyboardTriggerTimingRaw = SQLitePersistence.requiredText(from: statement, at: 6)

        return MossConfiguration(
            currentProviderID: currentProviderID,
            providers: providers,
            compactStatus: CompactSystemStatusOption(rawValue: compactStatusRaw) ?? .defaultOption,
            compactSideWidth: compactSideWidth,
            compactShowLeadingLogo: compactShowLeadingLogo,
            compactShowStatusIcon: compactShowStatusIcon,
            keyboardTriggerMode: KeyboardTriggerMode(rawValue: keyboardTriggerModeRaw) ?? .defaultOption,
            keyboardTriggerTiming: KeyboardTriggerTiming(rawValue: keyboardTriggerTimingRaw) ?? .defaultOption
        )
    }

    private func loadProviders(from db: OpaquePointer) throws -> [String: ProviderConfiguration] {
        let sql = """
        SELECT id, name, base_url, env_api_key, model_id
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

            let id = SQLitePersistence.requiredText(from: statement, at: 0)
            let name = SQLitePersistence.requiredText(from: statement, at: 1)
            let baseURL = SQLitePersistence.requiredText(from: statement, at: 2)
            let envAPIKey = SQLitePersistence.requiredText(from: statement, at: 3)
            let modelID = SQLitePersistence.requiredText(from: statement, at: 4)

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
                modelID: modelID
            )
        }

        return providers
    }

    private func save(_ configuration: MossConfiguration, in db: OpaquePointer) throws {
        try SQLitePersistence.beginTransaction(db: db)
        do {
            try SQLitePersistence.execute(db: db, sql: "DELETE FROM providers;")

            try insertProviders(configuration.providers, in: db)
            try upsertConfiguration(configuration, in: db)

            try SQLitePersistence.commitTransaction(db: db)
        } catch {
            SQLitePersistence.rollbackTransaction(db: db)
            throw error
        }
    }

    private func insertProviders(_ providers: [String: ProviderConfiguration], in db: OpaquePointer) throws {
        let sql = """
        INSERT INTO providers (id, name, base_url, env_api_key, model_id)
        VALUES (?, ?, ?, ?, ?);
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
            try SQLitePersistence.stepDone(statement: statement, db: db)
        }
    }

    private func upsertConfiguration(_ configuration: MossConfiguration, in db: OpaquePointer) throws {
        let sql = """
        INSERT INTO configuration (
            id,
            current_provider_id,
            compact_status,
            compact_side_width,
            compact_show_leading_logo,
            compact_show_status_icon,
            keyboard_trigger_mode,
            keyboard_trigger_timing,
            updated_at
        )
        VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            current_provider_id = excluded.current_provider_id,
            compact_status = excluded.compact_status,
            compact_side_width = excluded.compact_side_width,
            compact_show_leading_logo = excluded.compact_show_leading_logo,
            compact_show_status_icon = excluded.compact_show_status_icon,
            keyboard_trigger_mode = excluded.keyboard_trigger_mode,
            keyboard_trigger_timing = excluded.keyboard_trigger_timing,
            updated_at = excluded.updated_at;
        """

        let statement = try SQLitePersistence.prepare(db: db, sql: sql)
        defer { sqlite3_finalize(statement) }

        try SQLitePersistence.bindText(configuration.currentProviderID, at: 1, to: statement, db: db)
        try SQLitePersistence.bindText(configuration.compactStatus.rawValue, at: 2, to: statement, db: db)
        try SQLitePersistence.bindDouble(configuration.compactSideWidth, at: 3, to: statement, db: db)
        try SQLitePersistence.bindInt(configuration.compactShowLeadingLogo ? 1 : 0, at: 4, to: statement, db: db)
        try SQLitePersistence.bindInt(configuration.compactShowStatusIcon ? 1 : 0, at: 5, to: statement, db: db)
        try SQLitePersistence.bindText(configuration.keyboardTriggerMode.rawValue, at: 6, to: statement, db: db)
        try SQLitePersistence.bindText(configuration.keyboardTriggerTiming.rawValue, at: 7, to: statement, db: db)
        try SQLitePersistence.bindText(Date.now.formatted(.iso8601), at: 8, to: statement, db: db)
        try SQLitePersistence.stepDone(statement: statement, db: db)
    }
}
