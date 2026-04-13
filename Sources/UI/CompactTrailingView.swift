import Observation
import SwiftUI

struct CompactTrailingView: View {
    @Bindable var model: AgentSessionModel
    let onExpand: () -> Void

    var body: some View {
        let sideWidth = CompactNotchLayout.clampedSideWidth(model.compactSideWidth)
        let isAgentActive = model.runState != .idle

        Button(action: onExpand) {
            HStack(spacing: 5) {
                if isAgentActive {
                    Image(systemName: model.compactRuntimeSymbolName)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.74))
                        .contentTransition(.symbolEffect(.replace))
                } else if model.compactShowStatusIcon {
                    statusIcon
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.74))
                }

                Text(isAgentActive ? model.compactRuntimeValueText : model.compactStatusValueText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
                    .contentTransition(.opacity)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: isAgentActive)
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
        .accessibilityLabel(isAgentActive ? model.compactRuntimeAccessibilityLabel : model.compactStatusAccessibilityLabel)
    }

    @ViewBuilder
    private var statusIcon: some View {
        if model.compactStatusOption == .battery, model.compactStatusIsCharging {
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
