import Observation
import SwiftUI

struct CompactLeadingView: View {
    @Bindable var model: AgentSessionModel
    let onExpand: () -> Void

    @State private var isRotating = false

    var body: some View {
        let sideWidth = CompactNotchLayout.clampedSideWidth(model.compactSideWidth)
        let showLogo = model.compactShowLeadingLogo || model.isTurnInProgress

        Button(action: onExpand) {
            HStack(spacing: 0) {
                if showLogo {
                    MossLogoMark(size: 13)
                        .foregroundStyle(.white)
                        .rotationEffect(.degrees(isRotating ? 360 : 0))
                        .animation(
                            model.isTurnInProgress
                                ? .linear(duration: 1.5).repeatForever(autoreverses: false)
                                : .spring(duration: 0.3),
                            value: isRotating
                        )
                }
            }
            .frame(
                width: sideWidth,
                height: CompactNotchLayout.sideHeight,
                alignment: .leading
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(width: sideWidth, height: CompactNotchLayout.sideHeight, alignment: .leading)
        .environment(\.colorScheme, .dark)
        .accessibilityLabel("Open Moss")
        .onAppear {
            isRotating = model.isTurnInProgress
        }
        .onChange(of: model.isTurnInProgress) { _, newValue in
            isRotating = newValue
        }
    }
}
