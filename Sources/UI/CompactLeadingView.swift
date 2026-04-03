import Observation
import SwiftUI

struct CompactLeadingView: View {
    @Bindable var model: AgentSessionModel
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            HStack {
                Image(systemName: model.isLoading ? "ellipsis" : "sparkles")
                    .foregroundStyle(.white)
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("Open Memo")
    }
}
