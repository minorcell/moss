import Observation
import SwiftUI

struct AgentApprovalCardView: View {
    @Bindable var model: AgentSessionModel
    let approval: AgentPendingApproval

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Approval Required")
                .font(.callout)
                .bold()
                .foregroundStyle(.white)

            Text(approval.summary)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.78))

            Text("Tool: \(approval.call.name)")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))

            Text("Args: \(approval.call.argumentsSummary)")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(2)

            HStack(spacing: 10) {
                Button("Approve", systemImage: "checkmark", action: model.approvePendingAction)
                    .buttonStyle(.borderedProminent)
                    .tint(.green)

                Button("Reject", systemImage: "xmark", action: model.rejectPendingAction)
                    .buttonStyle(.bordered)
            }
        }
        .padding(10)
        .background(.orange.opacity(0.15))
        .clipShape(.rect(cornerRadius: 12))
    }
}
