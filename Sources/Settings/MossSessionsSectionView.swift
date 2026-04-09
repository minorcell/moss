import Observation
import SwiftUI

private struct SessionTurnRowView: View {
    let turn: ConversationTurn

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: stateIcon)
                .font(.caption2)
                .foregroundStyle(stateColor)
                .frame(width: 14)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(turn.goal)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)

                Text(turn.startedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.4))
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(.white.opacity(0.04))
        .clipShape(.rect(cornerRadius: 8))
    }

    private var stateIcon: String {
        switch turn.runState {
        case .completed: "checkmark.circle.fill"
        case .failed:    "xmark.circle.fill"
        default:         "circle.dotted"
        }
    }

    private var stateColor: Color {
        switch turn.runState {
        case .completed: .green.opacity(0.8)
        case .failed:    .red.opacity(0.8)
        default:         .white.opacity(0.4)
        }
    }
}

struct MossSessionsSectionView: View {
    @Bindable var viewModel: MossSettingsViewModel
    @State private var isConfirmingDeleteAll = false

    var body: some View {
        MossSettingsPanel(cornerRadius: 18, backgroundOpacity: 0.06) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Text("Sessions")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("\(viewModel.turnCount)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer(minLength: 0)

                    Button("Reveal", systemImage: "folder") {
                        viewModel.revealSessionsInFinder()
                    }
                    .buttonStyle(SettingsButtonStyle())

                    Button("Refresh", systemImage: "arrow.clockwise") {
                        viewModel.reloadSessions()
                    }
                    .buttonStyle(SettingsButtonStyle())
                }

                MossSettingsLabeledControl(title: "Memory Window") {
                    MossSettingsPanel {
                        VStack(alignment: .leading, spacing: 8) {
                            Stepper(value: $viewModel.sessionMemoryMinutes, in: 1...60, step: 1) {
                                HStack {
                                    Text("Remember context after collapse")
                                        .foregroundStyle(.white)
                                    Spacer(minLength: 0)
                                    Text("\(viewModel.sessionMemoryMinutes) min")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.white.opacity(0.8))
                                }
                            }
                            .tint(.white.opacity(0.78))

                            Text("Reopen quickly to continue seamlessly; reopen after this window to start clean.")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 12)
                    }
                }

                if viewModel.turns.isEmpty {
                    VStack(spacing: 6) {
                        Text("No conversation history yet.")
                            .foregroundStyle(.white.opacity(0.76))
                        Text("SQLite path: ~/.moss/storage.sqlite3")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .frame(maxWidth: .infinity, minHeight: 220, alignment: .center)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(viewModel.turns) { turn in
                                SessionTurnRowView(turn: turn)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .frame(minHeight: 220, maxHeight: 340)

                    Text("SQLite path: ~/.moss/storage.sqlite3")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.45))
                }

                HStack {
                    Button("Delete All", systemImage: "trash") {
                        isConfirmingDeleteAll = true
                    }
                    .buttonStyle(SettingsButtonStyle())

                    Spacer(minLength: 0)

                    Button("Reload", systemImage: "arrow.clockwise") {
                        viewModel.reloadAll()
                    }
                    .buttonStyle(SettingsButtonStyle())

                    Button("Save", systemImage: viewModel.saveButtonSymbolName) {
                        viewModel.saveConfiguration()
                    }
                    .buttonStyle(SettingsButtonStyle(prominence: .prominent))
                }
            }
            .padding(18)
        }
        .confirmationDialog(
            "Delete all sessions?",
            isPresented: $isConfirmingDeleteAll,
            titleVisibility: .visible
        ) {
            Button("Delete All", role: .destructive) {
                viewModel.deleteAllSessions()
            }
            Button("Cancel", role: .cancel) {
                isConfirmingDeleteAll = false
            }
        }
    }
}
