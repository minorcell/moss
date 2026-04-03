import Observation
import SwiftUI

struct ExpandedComposerView: View {
    @Bindable var model: AgentSessionModel
    let onSend: () -> Void
    let focusBinding: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 10) {
            TextField("问点什么...", text: $model.prompt)
                .focused(focusBinding)
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .onSubmit(onSend)
                .disabled(model.isLoading)

            Button("发送", systemImage: "arrow.up.circle.fill", action: onSend)
                .buttonStyle(.borderedProminent)
                .disabled(model.isLoading || model.trimmedPrompt.isEmpty)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.white.opacity(0.08))
        .clipShape(.rect(cornerRadius: 14))
    }
}
