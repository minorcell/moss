import Observation
import SwiftUI

struct CompactLeadingView: View {
    @Bindable var model: AgentSessionModel
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            HStack {
                if model.isLoading {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(.white)
                } else {
                    MossLogoMark(size: 13)
                        .foregroundStyle(.white)
                }
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("Open Memo")
    }
}
