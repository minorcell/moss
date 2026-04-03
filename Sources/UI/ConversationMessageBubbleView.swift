import SwiftUI

struct ConversationMessageBubbleView: View {
    let message: ConversationMessage

    var body: some View {
        HStack {
            if message.role == .assistant {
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
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(bubbleBackground)
            .clipShape(.rect(cornerRadius: 14))
            .textSelection(.enabled)
            .frame(maxWidth: 460, alignment: .leading)
    }

    private var bubbleBackground: some ShapeStyle {
        if message.role == .assistant {
            return AnyShapeStyle(.white.opacity(0.06))
        }

        return AnyShapeStyle(.white.opacity(0.12))
    }

    private var textForegroundStyle: AnyShapeStyle {
        return AnyShapeStyle(.white)
    }
}
