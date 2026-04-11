import Foundation
import Observation

struct EditableProvider: Identifiable, Hashable {
    let id: String
    var name: String
    var baseURL: String
    var envAPIKey: String
    var modelID: String

    var displayName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? "Untitled Provider" : trimmedName
    }
}

enum SettingsOperationStatus {
    case idle
    case success
    case error

    var symbolName: String {
        switch self {
        case .idle:
            return "circle.fill"
        case .success:
            return "checkmark.circle.fill"
        case .error:
            return "exclamationmark.triangle.fill"
        }
    }

    var opacity: Double {
        switch self {
        case .idle:
            return 0.34
        case .success:
            return 0.9
        case .error:
            return 0.92
        }
    }
}

@MainActor
@Observable
final class MossSettingsViewModel {
    enum Section: String, CaseIterable, Identifiable {
        case provider = "Provider"
        case appearance = "Appearance"
        case sessions = "Sessions"
        case voice = "Voice"

        var id: String {
            rawValue
        }

        var displayName: String {
            switch self {
            case .provider:
                return "Provider"
            case .appearance:
                return "Appearance"
            case .sessions:
                return "Sessions"
            case .voice:
                return "Voice"
            }
        }

        var symbolName: String {
            switch self {
            case .provider:
                return "cloud"
            case .appearance:
                return "paintpalette"
            case .sessions:
                return "bubble.left.and.bubble.right"
            case .voice:
                return "speaker.wave.3"
            }
        }
    }

    var selectedSection: Section = .provider

    var providers: [EditableProvider] = []
    var selectedProviderID = ""
    var currentProviderID = ""
    var sessionCount = 0
    var sessions: [ConversationSessionSummary] = []

    var providerName = ""
    var baseURL = ""
    var envAPIKey = ""
    var modelID = ""
    var compactStatusOption: CompactSystemStatusOption = .defaultOption
    var compactSideWidth = Double(CompactNotchLayout.defaultSideWidth)
    var compactShowLeadingLogo = true
    var compactShowStatusIcon = false
    var keyboardTriggerMode: KeyboardTriggerMode = .defaultOption
    var keyboardTriggerTiming: KeyboardTriggerTiming = .defaultOption
    var agentMaxSteps = AgentRuntimeConfiguration.default.maxSteps
    var agentStepTimeoutSeconds = AgentRuntimeConfiguration.default.stepTimeoutSeconds
    var agentApprovalPolicy: AgentApprovalPolicy = .requireForAnySideEffect
    var voiceSpeakEnabled: Bool = false
    var voiceSpeakRate: Double = 0.5
    var sessionMemoryMinutes = MossConfiguration.default.sessionMemoryMinutes

    let previewSynthesis: VoiceSynthesisService

    var operationStatus: SettingsOperationStatus = .idle
    var operationHint = "No recent changes."

    private let configurationStore: SQLiteConfigurationStore
    private let store: ConversationStore
    private let onConfigurationSaved: () -> Void

    init(
        configurationStore: SQLiteConfigurationStore = .init(),
        store: ConversationStore = .shared,
        subprocessSupervisor: SubprocessSupervisor = SubprocessSupervisor(),
        onConfigurationSaved: @escaping () -> Void = {}
    ) {
        self.previewSynthesis = VoiceSynthesisService(
            supervisor: subprocessSupervisor,
            scope: .settingsPreviewVoice
        )
        self.configurationStore = configurationStore
        self.store = store
        self.onConfigurationSaved = onConfigurationSaved
        reloadAll()
    }

    var canRemoveProvider: Bool {
        providers.count > 1 && selectedProvider != nil
    }

    var selectedProvider: EditableProvider? {
        providers.first(where: { $0.id == selectedProviderID })
    }

    var isSelectedProviderCurrent: Bool {
        selectedProviderID == currentProviderID && !selectedProviderID.isEmpty
    }

    var saveButtonSymbolName: String {
        switch operationStatus {
        case .idle:
            return "square.and.arrow.down"
        case .success:
            return "checkmark.circle.fill"
        case .error:
            return "exclamationmark.triangle.fill"
        }
    }

    func reloadAll() {
        loadConfiguration()
        operationStatus = .idle
        operationHint = "Settings loaded."
        reloadSessions()
    }

    func selectProvider(_ providerID: String) {
        persistSelectionEdits()
        selectedProviderID = providerID
        loadSelectedProviderIntoForm()
        operationStatus = .idle
        operationHint = "Editing \(selectedProvider?.displayName ?? "provider")."
    }

    func addProvider() {
        persistSelectionEdits()

        let seedName = "Provider \(providers.count + 1)"
        let providerID = makeUniqueProviderID(from: seedName)
        let provider = EditableProvider(
            id: providerID,
            name: seedName,
            baseURL: "https://api.deepseek.com/v1",
            envAPIKey: "DEEPSEEK_API_KEY",
            modelID: "deepseek-chat"
        )

        providers.append(provider)
        selectedProviderID = providerID
        if currentProviderID.trimmedNonEmpty == nil {
            currentProviderID = providerID
        }

        loadSelectedProviderIntoForm()
        operationStatus = .success
        operationHint = "Provider added."
    }

    func removeSelectedProvider() {
        guard canRemoveProvider else {
            setError("At least one provider is required.")
            return
        }

        guard let index = providers.firstIndex(where: { $0.id == selectedProviderID }) else {
            setError("Select a provider first.")
            return
        }

        let removed = providers.remove(at: index)
        if currentProviderID == removed.id {
            currentProviderID = providers.first?.id ?? ""
        }

        selectedProviderID = providers.first?.id ?? ""
        loadSelectedProviderIntoForm()
        operationStatus = .success
        operationHint = "Provider removed."
    }

    func setSelectedAsCurrentProvider() {
        guard selectedProvider != nil else {
            setError("Select a provider first.")
            return
        }

        currentProviderID = selectedProviderID
        operationStatus = .success
        operationHint = "Current provider updated."
    }

    func saveConfiguration() {
        persistSelectionEdits()
        guard validateProvidersForSave() else { return }
        guard let resolvedCurrentID = resolveCurrentProviderIDForSave() else { return }
        currentProviderID = resolvedCurrentID
        save(configuration: makeConfiguration())
    }

    func reloadSessions() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let sessions = await self.store.loadRecentSessions(limit: 999)
            self.sessions = sessions
            self.sessionCount = sessions.count
            self.operationStatus = .success
            self.operationHint = "Sessions refreshed."
        }
    }

    func deleteAllSessions() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.store.deleteAllSessions()
                self.sessions = []
                self.sessionCount = 0
                self.operationStatus = .success
                self.operationHint = "All conversation history deleted."
            } catch {
                self.setError("Failed to delete conversation history.")
            }
        }
    }

    func testVoice() {
        previewSynthesis.speak(sampleText(), rate: Float(voiceSpeakRate))
    }

    func stopVoice() {
        previewSynthesis.stop()
    }

    private func sampleText() -> String {
        "你好！有什么需要我帮你处理的吗？"
    }

    private func validateProvidersForSave() -> Bool {
        guard !providers.isEmpty else {
            setError("At least one provider is required.")
            return false
        }

        for provider in providers {
            if provider.name.trimmedNonEmpty == nil ||
                provider.baseURL.trimmedNonEmpty == nil ||
                provider.envAPIKey.trimmedNonEmpty == nil ||
                provider.modelID.trimmedNonEmpty == nil {
                setError("All fields must be filled for every provider.")
                return false
            }
        }

        return true
    }

    private func resolveCurrentProviderIDForSave() -> String? {
        if providers.contains(where: { $0.id == currentProviderID }) {
            return currentProviderID
        }
        guard let firstProviderID = providers.first?.id else {
            setError("At least one provider is required.")
            return nil
        }
        return firstProviderID
    }

    private func makeConfiguration() -> MossConfiguration {
        MossConfiguration(
            providers: makeProviderMap(),
            compactStatus: compactStatusOption,
            compactSideWidth: CompactNotchLayout.clampedSideWidth(compactSideWidth),
            compactShowLeadingLogo: compactShowLeadingLogo,
            compactShowStatusIcon: compactShowStatusIcon,
            keyboardTriggerMode: keyboardTriggerMode,
            keyboardTriggerTiming: keyboardTriggerTiming,
            agentMaxSteps: agentMaxSteps,
            agentStepTimeoutSeconds: agentStepTimeoutSeconds,
            agentApprovalPolicy: agentApprovalPolicy,
            voiceSpeakEnabled: voiceSpeakEnabled,
            voiceSpeakRate: voiceSpeakRate,
            sessionMemoryMinutes: max(1, min(60, sessionMemoryMinutes))
        )
    }

    private func makeProviderMap() -> [String: ProviderConfiguration] {
        Dictionary(
            uniqueKeysWithValues: providers.map { provider in
                (
                    provider.id,
                    ProviderConfiguration(
                        id: provider.id,
                        name: provider.name.trimmingCharacters(in: .whitespacesAndNewlines),
                        baseURL: provider.baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                        envAPIKey: provider.envAPIKey.trimmingCharacters(in: .whitespacesAndNewlines),
                        modelID: provider.modelID.trimmingCharacters(in: .whitespacesAndNewlines),
                        isCurrent: provider.id == currentProviderID
                    )
                )
            }
        )
    }

    private func save(configuration: MossConfiguration) {
        do {
            try configurationStore.save(configuration)
            operationStatus = .success
            operationHint = "Configuration saved."
            onConfigurationSaved()
        } catch {
            setError("Failed to save configuration.")
        }
    }

    private func loadConfiguration() {
        do {
            let configuration = try configurationStore.loadOrCreate()
            let loadedProviders = configuration.providers.values
                .map {
                    EditableProvider(
                        id: $0.id,
                        name: $0.name,
                        baseURL: $0.baseURL,
                        envAPIKey: $0.envAPIKey,
                        modelID: $0.modelID
                    )
                }
                .sorted(by: { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending })

            providers = loadedProviders
            currentProviderID = configuration.currentProvider?.id ?? providers.first?.id ?? ""
            compactStatusOption = configuration.compactStatus
            compactSideWidth = CompactNotchLayout.clampedSideWidth(configuration.compactSideWidth)
            compactShowLeadingLogo = configuration.compactShowLeadingLogo
            compactShowStatusIcon = configuration.compactShowStatusIcon
            keyboardTriggerMode = configuration.keyboardTriggerMode
            keyboardTriggerTiming = configuration.keyboardTriggerTiming
            agentMaxSteps = configuration.agentMaxSteps
            agentStepTimeoutSeconds = configuration.agentStepTimeoutSeconds
            agentApprovalPolicy = configuration.agentApprovalPolicy
            voiceSpeakEnabled = configuration.voiceSpeakEnabled
            voiceSpeakRate = configuration.voiceSpeakRate
            sessionMemoryMinutes = configuration.sessionMemoryMinutes

            if providers.contains(where: { $0.id == currentProviderID }) {
                selectedProviderID = currentProviderID
            } else {
                selectedProviderID = providers.first?.id ?? ""
                currentProviderID = selectedProviderID
            }
            loadSelectedProviderIntoForm()
        } catch {
            providers = []
            selectedProviderID = ""
            currentProviderID = ""
            providerName = ""
            baseURL = ""
            envAPIKey = ""
            modelID = ""
            compactStatusOption = .defaultOption
            compactSideWidth = Double(CompactNotchLayout.defaultSideWidth)
            compactShowLeadingLogo = true
            compactShowStatusIcon = false
            keyboardTriggerMode = .defaultOption
            keyboardTriggerTiming = .defaultOption
            agentMaxSteps = AgentRuntimeConfiguration.default.maxSteps
            agentStepTimeoutSeconds = AgentRuntimeConfiguration.default.stepTimeoutSeconds
            agentApprovalPolicy = .requireForAnySideEffect
            voiceSpeakEnabled = false
            voiceSpeakRate = 0.5
            sessionMemoryMinutes = MossConfiguration.default.sessionMemoryMinutes
            setError("Failed to load configuration.")
        }
    }

    private func loadSelectedProviderIntoForm() {
        guard let selectedProvider else {
            providerName = ""
            baseURL = ""
            envAPIKey = ""
            modelID = ""
            return
        }

        providerName = selectedProvider.name
        baseURL = selectedProvider.baseURL
        envAPIKey = selectedProvider.envAPIKey
        modelID = selectedProvider.modelID
    }

    private func persistSelectionEdits() {
        guard let selectedIndex = providers.firstIndex(where: { $0.id == selectedProviderID }) else {
            return
        }

        providers[selectedIndex].name = providerName
        providers[selectedIndex].baseURL = baseURL
        providers[selectedIndex].envAPIKey = envAPIKey
        providers[selectedIndex].modelID = modelID
    }

    private func makeUniqueProviderID(from rawName: String) -> String {
        let lowercased = rawName.lowercased()
        let slug = lowercased
            .replacingOccurrences(of: #"[^a-z0-9]+"#, with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))

        let base = slug.trimmedNonEmpty ?? "provider"
        var candidate = base
        var suffix = 2

        while providers.contains(where: { $0.id == candidate }) {
            candidate = "\(base)-\(suffix)"
            suffix += 1
        }

        return candidate
    }

    private func setError(_ hint: String) {
        operationStatus = .error
        operationHint = hint
    }
}
