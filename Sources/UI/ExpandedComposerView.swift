import Observation
import SwiftUI

struct ExpandedComposerView: View {
    @Bindable var model: AgentSessionModel
    let onSend: () -> Void
    let focusBinding: FocusState<Bool>.Binding

    var body: some View {
        let isRunning = model.isLoading || model.runState == .waitingApproval
        let canRun = model.trimmedPrompt.isEmpty == false && isRunning == false

        HStack(spacing: 10) {
            TextField("Describe a task for Moss...", text: $model.prompt)
                .focused(focusBinding)
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .onSubmit(onSend)
                .disabled(isRunning)

            Group {
                if isRunning {
                    Button("Cancel", systemImage: "stop.fill", action: model.cancelTaskRun)
                        .buttonStyle(.plain)
                        .symbolRenderingMode(.monochrome)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.red.opacity(0.25))
                        .clipShape(.capsule)
                } else {
                    Button("Run", systemImage: "arrow.up", action: onSend)
                        .buttonStyle(.plain)
                        .symbolRenderingMode(.monochrome)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white.opacity(canRun ? 0.95 : 0.52))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(canRun ? .white.opacity(0.18) : .white.opacity(0.08))
                        .clipShape(.capsule)
                        .disabled(canRun == false)
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: isRunning)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.white.opacity(0.08))
        .clipShape(.rect(cornerRadius: 14))
    }
}
