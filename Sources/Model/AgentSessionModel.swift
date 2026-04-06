import Foundation
import Observation

@MainActor
@Observable
final class AgentSessionModel {
    private static let clientInitializationError = "Model client initialization failed. Check ~/.moss/storage.sqlite3 and the environment variable declared in env_api_key."

    var prompt = ""
    var messages: [ConversationMessage] = []
    var errorMessage: String?
    var isLoading = false
    var focusRequestToken = UUID()
    var providerName = "Not Configured"
    var modelName = "Unknown Model"
    var lastActivityAt: Date?
    var compactStatusOption: CompactSystemStatusOption = .defaultOption
    var compactSideWidth: CGFloat = CompactNotchLayout.defaultSideWidth
    var compactStatusSymbolName = "clock"
    var compactStatusSymbolVariableValue: Double?
    var compactStatusIsCharging = false
    var compactStatusValueText = "--"
    var compactStatusAccessibilityLabel = "System status"
    var compactShowLeadingLogo = true
    var compactShowStatusIcon = false
    var keyboardTriggerMode: KeyboardTriggerMode = .defaultOption
    var keyboardTriggerTiming: KeyboardTriggerTiming = .defaultOption

    private var client: LLMClient?
    private let journal: SessionJournal?
    private var systemPrompt: String
    private var conversationMessages: [ChatCompletionsMessageRequest] = []
    private var compactStatusRefreshTask: Task<Void, Never>?

    init(
        client: LLMClient? = LLMClient.makeDefault(),
        journal: SessionJournal? = SessionJournal.shared
    ) {
        self.client = client
        self.journal = journal
        self.systemPrompt = SystemPromptProvider.load()
        self.conversationMessages = [Self.makeSystemMessage(content: systemPrompt)]

        applyConfiguration(Self.loadConfiguration())
        refreshCompactStatusSnapshot()
        startCompactStatusRefreshLoop()

        if client == nil {
            errorMessage = Self.clientInitializationError
        }

        Task { [weak self] in
            await self?.restoreConversationHistory()
        }
    }

    var trimmedPrompt: String {
        prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasConfiguredClient: Bool {
        client != nil
    }

    var statusTitle: String {
        if isLoading {
            return "Streaming"
        }

        if errorMessage?.trimmedNonEmpty != nil {
            return "Issue"
        }

        if hasConfiguredClient == false {
            return "Offline"
        }

        return "Ready"
    }

    var statusIconName: String {
        if isLoading {
            return "waveform"
        }

        if errorMessage?.trimmedNonEmpty != nil {
            return "exclamationmark.triangle.fill"
        }

        if hasConfiguredClient == false {
            return "wifi.slash"
        }

        return "checkmark.circle.fill"
    }

    var providerSummary: String {
        "\(providerName) · \(modelName)"
    }

    var topRailLeadingSummary: String {
        "\(statusTitle) · \(modelName)"
    }

    var topRailTrailingSummary: String {
        if let lastActivityAt {
            let time = lastActivityAt.formatted(date: .omitted, time: .shortened)
            return "\(promptCountLabel) · \(time)"
        }

        return promptCountLabel
    }

    var promptCountLabel: String {
        let promptCount = messages.reduce(into: 0) { count, message in
            if message.role == .user {
                count += 1
            }
        }

        if promptCount == 1 {
            return "1 prompt"
        }

        return "\(promptCount) prompts"
    }

    var activitySummary: String {
        guard let lastActivityAt else {
            return "No activity"
        }

        return "Updated \(lastActivityAt.formatted(date: .omitted, time: .shortened))"
    }

    var latestDisplayMessage: ConversationMessage? {
        if isLoading,
           let lastMessage = messages.last,
           lastMessage.role == .assistant {
            return lastMessage
        }

        if let latestAssistant = messages.last(where: { $0.role == .assistant && $0.rawText.trimmedNonEmpty != nil }) {
            return latestAssistant
        }

        return messages.last
    }

    func requestInputFocus() {
        focusRequestToken = UUID()
    }

    func reloadConfiguration() {
        applyConfiguration(Self.loadConfiguration())
        refreshCompactStatusSnapshot()
        startCompactStatusRefreshLoop()

        systemPrompt = SystemPromptProvider.load()
        ensureSystemPromptAtConversationStart()

        client = LLMClient.makeDefault(journal: journal)
        if client == nil {
            errorMessage = Self.clientInitializationError
            return
        }

        if errorMessage == Self.clientInitializationError {
            errorMessage = nil
        }
    }

    func sendPrompt() async {
        let cleanPrompt = trimmedPrompt
        guard cleanPrompt.isEmpty == false else { return }

        guard let client else {
            errorMessage = Self.clientInitializationError
            return
        }

        await recordUserMessage(cleanPrompt)

        isLoading = true
        errorMessage = nil

        defer {
            isLoading = false
        }

        let assistantMessageID = appendDisplayMessage(role: .assistant, text: "")

        do {
            let assistantText = try await streamAssistantMessage(
                using: client,
                assistantMessageID: assistantMessageID
            )
            await finalizeAssistantMessage(assistantText)
            prompt = ""
        } catch {
            handleSendError(error, assistantMessageID: assistantMessageID)
        }
    }

    private func recordUserMessage(_ content: String) async {
        appendDisplayMessage(role: .user, text: content)
        conversationMessages.append(ChatCompletionsMessageRequest(role: "user", content: content))
        await journal?.logConversationMessage(role: "user", content: content)
    }

    private func streamAssistantMessage(
        using client: LLMClient,
        assistantMessageID: UUID
    ) async throws -> String {
        try await client.streamReply(messages: conversationMessages) { [weak self] delta in
            await self?.appendAssistantDelta(delta, messageID: assistantMessageID)
        }

        guard let assistantText = messageText(for: assistantMessageID)?.trimmedNonEmpty else {
            removeMessage(id: assistantMessageID)
            throw LLMClientError.emptyModelResponse
        }

        return assistantText
    }

    private func finalizeAssistantMessage(_ assistantText: String) async {
        conversationMessages.append(
            ChatCompletionsMessageRequest(role: "assistant", content: assistantText)
        )
        await journal?.logConversationMessage(role: "assistant", content: assistantText)
    }

    private func handleSendError(_ error: Error, assistantMessageID: UUID) {
        if let currentText = messageText(for: assistantMessageID), currentText.trimmedNonEmpty == nil {
            removeMessage(id: assistantMessageID)
        }
        errorMessage = error.localizedDescription
        lastActivityAt = Date.now
    }

    private func appendAssistantDelta(_ delta: String, messageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].append(delta: delta)
        lastActivityAt = Date.now
    }

    @discardableResult
    private func appendDisplayMessage(role: ConversationMessageRole, text: String) -> UUID {
        let message = ConversationMessage(role: role, rawText: text)
        messages.append(message)
        lastActivityAt = Date.now
        return message.id
    }

    private func messageText(for messageID: UUID) -> String? {
        messages.first(where: { $0.id == messageID })?.rawText
    }

    private func removeMessage(id: UUID) {
        messages.removeAll(where: { $0.id == id })
    }

    private func restoreConversationHistory() async {
        guard let journal else { return }

        let history = await journal.loadConversationMessages()
        conversationMessages = [Self.makeSystemMessage(content: systemPrompt)] + history.filter { $0.role != "system" }

        messages = history.compactMap { message in
            guard let role = ConversationMessageRole(rawValue: message.role) else {
                return nil
            }

            return ConversationMessage(role: role, rawText: message.content)
        }

        if messages.isEmpty == false {
            lastActivityAt = Date.now
        }
    }

    private static func loadConfiguration(
        configurationStore: SQLiteConfigurationStore = .init()
    ) -> MossConfiguration? {
        guard let configuration = try? configurationStore.loadOrCreate() else {
            return nil
        }

        return configuration
    }

    private func ensureSystemPromptAtConversationStart() {
        conversationMessages.removeAll { $0.role == "system" }
        conversationMessages.insert(Self.makeSystemMessage(content: systemPrompt), at: 0)
    }

    private static func makeSystemMessage(content: String) -> ChatCompletionsMessageRequest {
        ChatCompletionsMessageRequest(role: "system", content: content)
    }

    private func applyConfiguration(_ configuration: MossConfiguration?) {
        if let provider = configuration?.currentProvider {
            providerName = provider.name
            modelName = provider.modelID
        } else {
            providerName = "Not Configured"
            modelName = "Unknown Model"
        }

        compactStatusOption = configuration?.compactStatus ?? .defaultOption
        compactSideWidth = CompactNotchLayout.clampedSideWidth(
            CGFloat(configuration?.compactSideWidth ?? Double(CompactNotchLayout.defaultSideWidth))
        )
        compactShowLeadingLogo = configuration?.compactShowLeadingLogo ?? true
        compactShowStatusIcon = configuration?.compactShowStatusIcon ?? false
        keyboardTriggerMode = configuration?.keyboardTriggerMode ?? .defaultOption
        keyboardTriggerTiming = configuration?.keyboardTriggerTiming ?? .defaultOption
    }

    private func refreshCompactStatusSnapshot(now: Date = .now) {
        let snapshot = CompactSystemStatusProvider.snapshot(for: compactStatusOption, now: now)
        compactStatusSymbolName = snapshot.symbolName
        compactStatusSymbolVariableValue = snapshot.symbolVariableValue
        compactStatusIsCharging = snapshot.isCharging
        compactStatusValueText = snapshot.valueText
        compactStatusAccessibilityLabel = snapshot.accessibilityLabel
    }

    private func startCompactStatusRefreshLoop() {
        compactStatusRefreshTask?.cancel()
        compactStatusRefreshTask = Task { [weak self] in
            while Task.isCancelled == false {
                guard let self else {
                    return
                }

                self.refreshCompactStatusSnapshot()
                let interval = self.compactStatusOption.refreshInterval
                try? await Task.sleep(for: interval)
            }
        }
    }
}
