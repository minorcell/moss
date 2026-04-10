import Observation
import SwiftUI

private struct SessionSummaryRowView: View {
    let session: ConversationSessionSummary

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: stateIcon)
                .font(.caption)
                .foregroundStyle(stateColor)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 4) {
                Text(session.displayGoal)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(metadataLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    private var stateIcon: String {
        session.turnCount > 0 ? "message.fill" : "message"
    }

    private var stateColor: Color {
        .secondary
    }

    private var metadataLine: String {
        let turnLabel = session.turnCount == 1 ? "1 turn" : "\(session.turnCount) turns"
        return "\(turnLabel) · active \(session.lastActivityAt.formatted(date: .abbreviated, time: .shortened))"
    }
}

struct MossSessionsSectionView: View {
    @Bindable var viewModel: MossSettingsViewModel
    @State private var isConfirmingDeleteAll = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                MossSettingsFormSection(title: "Session Management") {
                    MossSettingsFormRow(
                        title: "Session Count",
                        subtitle: "Total number of conversation sessions."
                    ) {
                        Text("\(viewModel.sessionCount)")
                            .font(.title2.bold().monospacedDigit())
                            .foregroundStyle(.primary)
                    }

                    MossSettingsFormRow(
                        title: "Memory Window",
                        subtitle: "Reopen quickly to continue seamlessly; reopen after this window to start clean."
                    ) {
                        HStack {
                            Stepper(
                                "\(viewModel.sessionMemoryMinutes) min",
                                value: $viewModel.sessionMemoryMinutes,
                                in: 1...60,
                                step: 1
                            )

                            Text("Remember context after collapse")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: 280)
                    }
                }

                if !viewModel.sessions.isEmpty {
                    MossSettingsFormSection(title: "Recent Sessions") {
                        ScrollView {
                            LazyVStack(spacing: 1) {
                                ForEach(viewModel.sessions) { session in
                                    SessionSummaryRowView(session: session)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .frame(minHeight: 200, maxHeight: 320)
                    }
                } else {
                    MossSettingsFormSection {
                        VStack(spacing: 8) {
                            Text("No sessions yet.")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Conversation history is managed automatically.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                    }
                }

                MossSettingsFormSection {
                    MossSettingsInlineFormRow {
                        HStack {
                            Button("Delete All", systemImage: "trash", role: .destructive) {
                                isConfirmingDeleteAll = true
                            }

                            Spacer()

                            Button("Refresh", systemImage: "arrow.clockwise", action: viewModel.reloadSessions)
                        }
                    }
                }

                MossSettingsActionBar(
                    onSave: viewModel.saveConfiguration,
                    onReload: viewModel.reloadAll,
                    saveButtonSymbolName: viewModel.saveButtonSymbolName
                )
            }
            .padding()
        }
        .confirmationDialog(
            "Delete all sessions?",
            isPresented: $isConfirmingDeleteAll,
            titleVisibility: .visible
        ) {
            Button("Delete All", role: .destructive) {
                viewModel.deleteAllSessions()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This action cannot be undone. All conversation history will be permanently deleted.")
        }
    }
}
