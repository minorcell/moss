import SwiftUI

struct ThinkingIndicatorView: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.3, paused: false)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate * 3)
            let dotCount = (tick % 3) + 1
            let dots = String(repeating: ".", count: dotCount)

            Text("Thinking\(dots)")
                .foregroundStyle(.secondary)
                .bold()
        }
    }
}
