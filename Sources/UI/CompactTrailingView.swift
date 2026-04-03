import Observation
import SwiftUI

struct CompactTrailingView: View {
    @Bindable var model: AgentSessionModel
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            HStack(spacing: 5) {
                if model.compactShowStatusIcon {
                    Image(systemName: model.compactStatusSymbolName)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.74))
                }
                Text(model.compactStatusValueText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
            }
            .frame(
                width: CompactNotchLayout.sideWidth,
                height: CompactNotchLayout.sideHeight,
                alignment: .trailing
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(width: CompactNotchLayout.sideWidth, height: CompactNotchLayout.sideHeight, alignment: .trailing)
        .accessibilityLabel(model.compactStatusAccessibilityLabel)
    }
}
