import SwiftUI

struct ConversationMessageBubbleView: View {
    let message: ConversationMessage
    var isAssistantStreaming = false

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            if message.role == .assistant {
                AssistantMessageLogoView(isStreaming: isAssistantStreaming)
                bubble
                Spacer(minLength: 20)
            } else {
                Spacer(minLength: 20)
                bubble
            }
        }
    }

    private var bubble: some View {
        Text(message.renderedText)
            .foregroundStyle(textForegroundStyle)
            .lineSpacing(4)
            .padding(.vertical, message.role == .assistant ? 0 : 10)
            .padding(.horizontal, message.role == .assistant ? 0 : 12)
            .background(bubbleBackground)
            .textSelection(.enabled)
            .frame(maxWidth: 460, alignment: .leading)
    }

    private var bubbleBackground: some ShapeStyle {
        if message.role == .assistant {
            return AnyShapeStyle(.clear)
        }

        return AnyShapeStyle(.white.opacity(0.12))
    }

    private var textForegroundStyle: AnyShapeStyle {
        return AnyShapeStyle(.white)
    }
}

private struct AssistantMessageLogoView: View {
    let isStreaming: Bool
    @State private var isRotating = false

    var body: some View {
        MossLogoMark(size: 12)
            .foregroundStyle(.white.opacity(0.84))
            .frame(width: 12, height: 12)
            .rotationEffect(.degrees(isRotating ? 360 : 0))
            .animation(
                isStreaming
                    ? .timingCurve(0.36, 0.0, 0.64, 1.0, duration: 1.2).repeatForever(autoreverses: false)
                    : .linear(duration: 0),
                value: isRotating
            )
            .padding(.top, 2)
            .onAppear {
                isRotating = isStreaming
            }
            .onChange(of: isStreaming) { _, newValue in
                isRotating = newValue
            }
    }
}
