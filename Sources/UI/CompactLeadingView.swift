import Observation
import SwiftUI

struct CompactLeadingView: View {
    @Bindable var model: AgentSessionModel
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            HStack(spacing: 0) {
                if model.compactShowLeadingLogo {
                    MossLogoMark(size: 13)
                        .foregroundStyle(.white)
                }
            }
            .frame(
                width: CompactNotchLayout.sideWidth,
                height: CompactNotchLayout.sideHeight,
                alignment: .leading
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(width: CompactNotchLayout.sideWidth, height: CompactNotchLayout.sideHeight, alignment: .leading)
        .accessibilityLabel("Open Memo")
    }
}
