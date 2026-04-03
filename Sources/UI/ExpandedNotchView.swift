import Observation
import SwiftUI

struct ExpandedNotchView: View {
    @Bindable var model: AgentSessionModel
    let onSend: () -> Void

    @FocusState private var isInputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ExpandedNotchHeaderView()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let latestMessage = model.latestDisplayMessage,
                       latestMessage.rawText.trimmedNonEmpty != nil {
                        ConversationMessageBubbleView(message: latestMessage)
                    } else {
                        Text("输入问题后按 Enter 发送。")
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 10)
                    }

                    if model.isLoading {
                        ThinkingIndicatorView()
                            .padding(.horizontal, 6)
                    }

                    if let errorMessage = model.errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .padding(.horizontal, 6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(minHeight: 150, maxHeight: 220)

            ExpandedComposerView(
                model: model,
                onSend: onSend,
                focusBinding: $isInputFocused
            )
        }
        .padding(14)
        .frame(width: 580)
        .background(.black.opacity(0.96))
        .clipShape(.rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
        .onAppear {
            requestInputFocus()
        }
        .onChange(of: model.focusRequestToken) { _, _ in
            requestInputFocus()
        }
    }

    private func requestInputFocus() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(70))
            isInputFocused = true
        }
    }
}
