import Observation
import SwiftUI

struct ExpandedNotchHeaderView: View {
    @Bindable var model: AgentSessionModel

    var body: some View {
        HStack(spacing: 0) {
            summaryLabel(
                systemImage: model.statusIconName,
                text: model.topRailLeadingSummary
            )

            Spacer(minLength: 128)

            summaryLabel(
                systemImage: "clock",
                text: model.topRailTrailingSummary
            )
        }
        .frame(height: 20)
    }

    private func summaryLabel(systemImage: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.caption2)
            Text(text)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(.white.opacity(0.74))
    }
}
