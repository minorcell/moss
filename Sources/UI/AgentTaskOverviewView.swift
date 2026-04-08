import Observation
import SwiftUI

struct AgentTaskOverviewView: View {
    @Bindable var model: AgentSessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(model.turnMessages) { turn in
                UserTurnMessageView(text: turn.userText)
                MossTurnMessageView(
                    lines: turn.assistantLines,
                    isTurnRunning: turn.id == model.currentTurnTaskID && model.isTurnInProgress
                )
            }
        }
    }
}

private struct UserTurnMessageView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.white.opacity(0.94))
            .lineSpacing(3)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MossTurnMessageView: View {
    let lines: [AgentTurnLine]
    let isTurnRunning: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            TurnRunningLogoView(isRunning: isTurnRunning)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 8) {
                if lines.isEmpty == false {
                    ForEach(lines) { line in
                        AgentTurnLineRowView(line: line)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
    }
}

private struct TurnRunningLogoView: View {
    let isRunning: Bool
    @State private var isRotating = false

    var body: some View {
        MossLogoMark(size: 12)
            .foregroundStyle(.white.opacity(0.84))
            .rotationEffect(.degrees(isRotating ? 360 : 0))
            .animation(
                isRunning
                    ? .timingCurve(0.36, 0.0, 0.64, 1.0, duration: 1.2).repeatForever(autoreverses: false)
                    : .linear(duration: 0),
                value: isRotating
            )
            .onAppear {
                isRotating = isRunning
            }
            .onChange(of: isRunning) { _, newValue in
                isRotating = newValue
            }
    }
}

private struct AgentTurnLineRowView: View {
    let line: AgentTurnLine

    var body: some View {
        switch line.kind {
        case .tool(let name, _):
            HStack(spacing: 5) {
                Image(systemName: iconName)
                    .font(.caption2)
                    .foregroundStyle(iconColor)
                Text(name)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
        case .reasoning, .final, .failure:
            Text(line.text)
                .font(.callout)
                .foregroundStyle(textColor)
                .lineSpacing(3)
                .textSelection(.enabled)
        }
    }

    private var iconName: String {
        switch line.kind {
        case .reasoning:
            return "circle"
        case .tool(_, let status):
            switch status {
            case .pending, .running:
                return "clock"
            case .completed:
                return "checkmark.circle.fill"
            case .failed:
                return "xmark.octagon.fill"
            case .blocked:
                return "hand.raised.fill"
            }
        case .final:
            return "checkmark.seal.fill"
        case .failure:
            return "exclamationmark.triangle.fill"
        }
    }

    private var textColor: Color {
        switch line.kind {
        case .failure:
            return .red.opacity(0.95)
        default:
            return .white.opacity(0.92)
        }
    }

    private var iconColor: Color {
        switch line.kind {
        case .reasoning:
            return .white.opacity(0.35)
        case .tool(_, let status):
            switch status {
            case .pending:
                return .white.opacity(0.6)
            case .running:
                return .yellow.opacity(0.9)
            case .completed:
                return .green.opacity(0.9)
            case .failed:
                return .red.opacity(0.9)
            case .blocked:
                return .orange.opacity(0.9)
            }
        case .final:
            return .green.opacity(0.9)
        case .failure:
            return .red.opacity(0.9)
        }
    }
}
