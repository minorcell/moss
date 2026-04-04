import SwiftUI

struct ThinkingIndicatorView: View {
    @State private var isRotating = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.3, paused: false)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate * 3)
            let dotCount = (tick % 3) + 1
            let dots = String(repeating: ".", count: dotCount)

            HStack(spacing: 6) {
                MossLogoMark(size: 12)
                    .foregroundStyle(.white.opacity(0.82))
                    .rotationEffect(.degrees(isRotating ? 360 : 0))
                    .animation(
                        .timingCurve(0.36, 0.0, 0.64, 1.0, duration: 1.2)
                            .repeatForever(autoreverses: false),
                        value: isRotating
                    )

                Text("Thinking\(dots)")
                    .foregroundStyle(.white.opacity(0.72))
                    .bold()
            }
            .onAppear {
                isRotating = true
            }
        }
    }
}
