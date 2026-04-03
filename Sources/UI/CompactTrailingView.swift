import Observation
import SwiftUI

struct CompactTrailingView: View {
    @Bindable var model: AgentSessionModel
    let onExpand: () -> Void

    var body: some View {
        Button("System Functions", systemImage: "controlcenter", action: onExpand)
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.6))
            .font(.system(size: 12, weight: .medium))
            .frame(width: 24, height: 24)
            .accessibilityLabel("System Functions")
    }
}
