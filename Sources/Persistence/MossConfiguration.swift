import Foundation

struct ProviderConfiguration: Sendable {
    let id: String
    let name: String
    let baseURL: String
    let envAPIKey: String
    let modelID: String
}

struct MossConfiguration: Sendable {
    let currentProviderID: String
    let providers: [String: ProviderConfiguration]
    let compactStatus: CompactSystemStatusOption
    let compactSideWidth: Double
    let compactShowLeadingLogo: Bool
    let compactShowStatusIcon: Bool
    let keyboardTriggerMode: KeyboardTriggerMode
    let keyboardTriggerTiming: KeyboardTriggerTiming

    var currentProvider: ProviderConfiguration? {
        providers[currentProviderID]
    }

    static var `default`: MossConfiguration {
        let provider = ProviderConfiguration(
            id: "deepseek",
            name: "DeepSeek",
            baseURL: "https://api.deepseek.com/v1",
            envAPIKey: "DEEPSEEK_API_KEY",
            modelID: "deepseek-chat"
        )

        return MossConfiguration(
            currentProviderID: provider.id,
            providers: [provider.id: provider],
            compactStatus: .defaultOption,
            compactSideWidth: Double(CompactNotchLayout.defaultSideWidth),
            compactShowLeadingLogo: true,
            compactShowStatusIcon: false,
            keyboardTriggerMode: .defaultOption,
            keyboardTriggerTiming: .defaultOption
        )
    }
}
