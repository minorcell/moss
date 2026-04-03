import Foundation

enum ConversationMessageRole: String, Sendable {
    case user
    case assistant
}

struct ConversationMessage: Identifiable, Sendable {
    let id: UUID
    let role: ConversationMessageRole
    var rawText: String
    var renderedText: AttributedString

    init(id: UUID = UUID(), role: ConversationMessageRole, rawText: String) {
        self.id = id
        self.role = role
        self.rawText = rawText
        self.renderedText = Self.renderMarkdown(rawText)
    }

    mutating func append(delta: String) {
        rawText.append(delta)
        renderedText = Self.renderMarkdown(rawText)
    }

    static func renderMarkdown(_ text: String) -> AttributedString {
        do {
            return try AttributedString(
                markdown: text,
                options: .init(interpretedSyntax: .full)
            )
        } catch {
            return AttributedString(text)
        }
    }
}
