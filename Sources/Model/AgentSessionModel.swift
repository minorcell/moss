import Foundation
import Observation

@MainActor
@Observable
final class AgentSessionModel {
    var prompt = ""
    var messages: [ConversationMessage] = []
    var errorMessage: String?
    var isLoading = false
    var focusRequestToken = UUID()

    private let client: LLMClient?
    private let journal: SessionJournal?
    private var conversationMessages: [ChatCompletionsMessageRequest] = []

    init(
        client: LLMClient? = LLMClient.makeDefault(),
        journal: SessionJournal? = SessionJournal.shared
    ) {
        self.client = client
        self.journal = journal

        if client == nil {
            errorMessage = "模型客户端初始化失败，请检查 ~/.moss/config.toml 与 env_api_key 对应的环境变量。"
        }

        Task { [weak self] in
            await self?.restoreConversationHistory()
        }
    }

    var trimmedPrompt: String {
        prompt.trimmingCharacters(in: .whitespacesAndNewlines)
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

    func sendPrompt() async {
        let cleanPrompt = trimmedPrompt
        guard cleanPrompt.isEmpty == false else { return }

        guard let client else {
            errorMessage = "模型客户端初始化失败，请检查 ~/.moss/config.toml 与 env_api_key 对应的环境变量。"
            return
        }

        appendDisplayMessage(role: .user, text: cleanPrompt)

        let userMessage = ChatCompletionsMessageRequest(role: "user", content: cleanPrompt)
        conversationMessages.append(userMessage)
        await journal?.logConversationMessage(role: "user", content: cleanPrompt)

        isLoading = true
        errorMessage = nil

        defer {
            isLoading = false
        }

        let assistantMessageID = appendDisplayMessage(role: .assistant, text: "")

        do {
            try await client.streamReply(messages: conversationMessages) { [weak self] delta in
                await self?.appendAssistantDelta(delta, messageID: assistantMessageID)
            }

            guard let assistantText = messageText(for: assistantMessageID)?.trimmedNonEmpty else {
                removeMessage(id: assistantMessageID)
                throw LLMClientError.emptyModelResponse
            }

            conversationMessages.append(
                ChatCompletionsMessageRequest(role: "assistant", content: assistantText)
            )
            await journal?.logConversationMessage(role: "assistant", content: assistantText)
            prompt = ""
        } catch {
            if let currentText = messageText(for: assistantMessageID), currentText.trimmedNonEmpty == nil {
                removeMessage(id: assistantMessageID)
            }
            errorMessage = error.localizedDescription
        }
    }

    private func appendAssistantDelta(_ delta: String, messageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[index].append(delta: delta)
    }

    @discardableResult
    private func appendDisplayMessage(role: ConversationMessageRole, text: String) -> UUID {
        let message = ConversationMessage(role: role, rawText: text)
        messages.append(message)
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
        guard history.isEmpty == false else { return }

        conversationMessages = history

        messages = history.compactMap { message in
            guard let role = ConversationMessageRole(rawValue: message.role) else {
                return nil
            }

            return ConversationMessage(role: role, rawText: message.content)
        }
    }
}
