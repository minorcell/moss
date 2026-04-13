import SwiftUI

struct ActiveToolIndicatorView: View {
    let line: AgentTurnLine

    var body: some View {
        if case .tool = line.kind {
            Text(line.text)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.52))
                .lineLimit(1)
                .contentTransition(.opacity)
        }
    }
}
