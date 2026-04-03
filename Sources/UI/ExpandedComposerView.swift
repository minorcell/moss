import Observation
import SwiftUI

struct ExpandedComposerView: View {
    @Bindable var model: AgentSessionModel
    let onSend: () -> Void
    let focusBinding: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 10) {
            TextField("Ask Moss...", text: $model.prompt)
                .focused(focusBinding)
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .onSubmit(onSend)
                .disabled(model.isLoading)

            Button("Send", systemImage: "arrow.up", action: onSend)
                .buttonStyle(.plain)
                .symbolRenderingMode(.monochrome)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.white.opacity((model.isLoading || model.trimmedPrompt.isEmpty) ? 0.52 : 0.95))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background((model.isLoading || model.trimmedPrompt.isEmpty) ? .white.opacity(0.08) : .white.opacity(0.18))
                .clipShape(.capsule)
                .disabled(model.isLoading || model.trimmedPrompt.isEmpty)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.white.opacity(0.08))
        .clipShape(.rect(cornerRadius: 14))
    }
}
