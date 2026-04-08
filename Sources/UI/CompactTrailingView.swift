import Observation
import SwiftUI

struct CompactTrailingView: View {
    @Bindable var model: AgentSessionModel
    let onExpand: () -> Void

    var body: some View {
        let sideWidth = CompactNotchLayout.clampedSideWidth(model.compactSideWidth)
        let displayValue = model.compactRuntimeValueText

        Button(action: onExpand) {
            HStack(spacing: 5) {
                if model.compactShowStatusIcon {
                    statusIcon
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.74))
                }
                Text(displayValue)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
            }
            .frame(
                width: sideWidth,
                height: CompactNotchLayout.sideHeight,
                alignment: .trailing
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(width: sideWidth, height: CompactNotchLayout.sideHeight, alignment: .trailing)
        .environment(\.colorScheme, .dark)
        .accessibilityLabel(model.compactRuntimeAccessibilityLabel)
    }

    @ViewBuilder
    private var statusIcon: some View {
        if model.runState != .idle {
            Image(systemName: model.statusIconName)
                .symbolRenderingMode(.hierarchical)
        } else if model.compactStatusOption == .battery, model.compactStatusIsCharging {
            HStack(spacing: 2) {
                Image(systemName: "bolt.fill")
                batteryOrDefaultIcon
            }
            .symbolRenderingMode(.hierarchical)
        } else {
            batteryOrDefaultIcon
                .symbolRenderingMode(.hierarchical)
        }
    }

    @ViewBuilder
    private var batteryOrDefaultIcon: some View {
        if let variableValue = model.compactStatusSymbolVariableValue {
            Image(systemName: model.compactStatusSymbolName, variableValue: variableValue)
        } else {
            Image(systemName: model.compactStatusSymbolName)
        }
    }
}
