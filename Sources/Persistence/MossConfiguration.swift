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

    var currentProvider: ProviderConfiguration? {
        providers[currentProviderID]
    }

    static var `default`: MossConfiguration {
        let provider = ProviderConfiguration(
            id: "linkingai",
            name: "LinkingAI",
            baseURL: "https://openai.qnlinking.com/v1",
            envAPIKey: "LINKINGAI_API_KEY",
            modelID: "gpt-5.4-mini"
        )

        return MossConfiguration(
            currentProviderID: provider.id,
            providers: [provider.id: provider],
            compactStatus: .defaultOption,
            compactSideWidth: Double(CompactNotchLayout.defaultSideWidth),
            compactShowLeadingLogo: true,
            compactShowStatusIcon: false
        )
    }
}
