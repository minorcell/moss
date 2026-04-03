import Observation
import SwiftUI

struct CompactTrailingView: View {
    @Bindable var model: AgentSessionModel
    let onExpand: () -> Void

    var body: some View {
        Button("Open Memo", systemImage: model.isLoading ? "ellipsis" : "sparkles", action: onExpand)
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .rotationEffect(.degrees(180))
            .accessibilityLabel("Open Memo")
    }
}
