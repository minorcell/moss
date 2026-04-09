import Foundation

struct ProviderConfiguration: Sendable {
    let id: String
    let name: String
    let baseURL: String
    let envAPIKey: String
    let modelID: String
    let isCurrent: Bool
}

struct MossConfiguration: Sendable {
    let providers: [String: ProviderConfiguration]
    let compactStatus: CompactSystemStatusOption
    let compactSideWidth: Double
    let compactShowLeadingLogo: Bool
    let compactShowStatusIcon: Bool
    let keyboardTriggerMode: KeyboardTriggerMode
    let keyboardTriggerTiming: KeyboardTriggerTiming
    let agentMaxSteps: Int
    let agentStepTimeoutSeconds: Int
    let agentApprovalPolicy: AgentApprovalPolicy
    let voiceSpeakEnabled: Bool
    let voiceSpeakRate: Double
    let sessionMemoryMinutes: Int

    var currentProvider: ProviderConfiguration? {
        providers.values.first(where: \.isCurrent) ?? providers.values.first
    }

    var agentRuntimeConfiguration: AgentRuntimeConfiguration {
        AgentRuntimeConfiguration(
            maxSteps: agentMaxSteps,
            stepTimeoutSeconds: agentStepTimeoutSeconds,
            approvalPolicy: agentApprovalPolicy
        )
    }

    static var `default`: MossConfiguration {
        let provider = ProviderConfiguration(
            id: "deepseek",
            name: "DeepSeek",
            baseURL: "https://api.deepseek.com/v1",
            envAPIKey: "DEEPSEEK_API_KEY",
            modelID: "deepseek-chat",
            isCurrent: true
        )

        return MossConfiguration(
            providers: [provider.id: provider],
            compactStatus: .defaultOption,
            compactSideWidth: Double(CompactNotchLayout.defaultSideWidth),
            compactShowLeadingLogo: true,
            compactShowStatusIcon: false,
            keyboardTriggerMode: .defaultOption,
            keyboardTriggerTiming: .defaultOption,
            agentMaxSteps: AgentRuntimeConfiguration.default.maxSteps,
            agentStepTimeoutSeconds: AgentRuntimeConfiguration.default.stepTimeoutSeconds,
            agentApprovalPolicy: .requireForAnySideEffect,
            voiceSpeakEnabled: false,
            voiceSpeakRate: 0.5,
            sessionMemoryMinutes: 7
        )
    }
}
