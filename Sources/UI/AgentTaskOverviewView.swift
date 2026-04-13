import Observation
import SwiftUI

struct AgentTaskOverviewView: View {
    @Bindable var model: AgentSessionModel

    var body: some View {
        if let message = model.turnMessages.first {
            VStack(alignment: .leading, spacing: 12) {
                UserTurnMessageView(text: message.userText)
                    .transition(.opacity.combined(with: .offset(y: 4)))
                MossTurnMessageView(
                    lines: message.assistantLines,
                    isTurnRunning: model.isTurnInProgress,
                    activeToolLine: model.activeToolLine,
                    completedToolCount: model.completedToolCount
                )
                .transition(.opacity)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: model.isTurnInProgress)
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
    let activeToolLine: AgentTurnLine?
    let completedToolCount: Int

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            TurnRunningLogoView(isRunning: isTurnRunning)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 8) {
                if isTurnRunning {
                    runningContent
                } else {
                    settledContent
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var runningContent: some View {
        if let active = activeToolLine {
            ActiveToolIndicatorView(line: active)
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: active.id)
        }

        if let reasoningText = latestReasoningText {
            Text(reasoningText)
                .font(.callout)
                .foregroundStyle(.white.opacity(0.92))
                .lineSpacing(3)
                .transition(.opacity.combined(with: .offset(y: 2)))
        }
    }

    @ViewBuilder
    private var settledContent: some View {
        if completedToolCount > 0 {
            Text("Executed \(completedToolCount) tools")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.38))
                .transition(.opacity)
        }

        ForEach(finalLines) { line in
            SettledLineRowView(line: line)
                .transition(.opacity.combined(with: .offset(y: 2)))
        }
    }

    private var latestReasoningText: String? {
        lines.reversed().first {
            if case .reasoning = $0.kind { return true }
            return false
        }?.text
    }

    private var finalLines: [AgentTurnLine] {
        lines.filter {
            switch $0.kind {
            case .final, .failure: return true
            default: return false
            }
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
                    ? .linear(duration: 1.5).repeatForever(autoreverses: false)
                    : .spring(duration: 0.2),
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

private struct SettledLineRowView: View {
    let line: AgentTurnLine

    var body: some View {
        switch line.kind {
        case .final:
            Text(line.text)
                .font(.callout)
                .foregroundStyle(.white.opacity(0.92))
                .lineSpacing(3)
                .textSelection(.enabled)
        case .failure:
            Text(line.text)
                .font(.callout)
                .foregroundStyle(.red.opacity(0.95))
                .lineSpacing(3)
                .textSelection(.enabled)
        default:
            EmptyView()
        }
    }
}
