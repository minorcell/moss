import Observation
import SwiftUI

struct AgentRuntimeControlBarView: View {
    @Bindable var model: AgentSessionModel

    var body: some View {
        HStack(spacing: 10) {
            if model.runState == .failed || model.runState == .cancelled {
                Button("Resume", systemImage: "play.fill", action: model.resumeTaskRun)
                    .buttonStyle(.bordered)

                Button("Retry", systemImage: "arrow.clockwise", action: model.retryTaskRun)
                    .buttonStyle(.bordered)
            }

            Spacer(minLength: 0)
        }
    }
}
