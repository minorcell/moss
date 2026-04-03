import Observation
import SwiftUI

struct ExpandedNotchView: View {
    @Bindable var model: AgentSessionModel
    let onSend: () -> Void

    @FocusState private var isInputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let latestMessage = model.latestDisplayMessage,
                       latestMessage.rawText.trimmedNonEmpty != nil {
                        ConversationMessageBubbleView(message: latestMessage)
                    } else if model.isLoading == false {
                        Text("Press Enter to send your prompt.")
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
            .frame(minHeight: 120, maxHeight: 190)

            ExpandedComposerView(
                model: model,
                onSend: onSend,
                focusBinding: $isInputFocused
            )
        }
        .padding(.horizontal, 14)
        .padding(.top, 24)
        .padding(.bottom, 6)
        .frame(width: 580)
        .background(.black)
        .clipShape(.rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
        .overlay(alignment: .top) {
            ExpandedNotchHeaderView(model: model)
                .padding(.horizontal, 22)
                .padding(.top, 6)
                .offset(y: -24)
        }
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
