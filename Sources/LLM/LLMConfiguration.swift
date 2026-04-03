import Foundation

struct LLMConfiguration: Sendable {
    let providerID: String
    let providerName: String
    let envAPIKey: String
    let baseURL: URL
    let model: String
    let apiKey: String

    static func load(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        configurationStore: SQLiteConfigurationStore = .init()
    ) -> LLMConfiguration? {
        guard let configuration = try? configurationStore.loadOrCreate(),
              let provider = configuration.currentProvider,
              let baseURL = URL(string: provider.baseURL) else {
            return nil
        }

        let rawKey = environment[provider.envAPIKey]?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let apiKey = rawKey, apiKey.isEmpty == false else {
            return nil
        }

        return LLMConfiguration(
            providerID: provider.id,
            providerName: provider.name,
            envAPIKey: provider.envAPIKey,
            baseURL: baseURL,
            model: provider.modelID,
            apiKey: apiKey
        )
    }
}
