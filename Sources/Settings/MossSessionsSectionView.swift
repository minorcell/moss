import Observation
import SwiftUI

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

                VStack(alignment: .leading, spacing: 6) {
                    if viewModel.turnCount == 0 {
                        Text("No conversation history yet.")
                            .foregroundStyle(.white.opacity(0.76))
                    } else {
                        Text("\(viewModel.turnCount) conversation turn(s) stored.")
                            .foregroundStyle(.white.opacity(0.76))
                    }
                    Text("SQLite path: ~/.moss/storage.sqlite3")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, minHeight: 220, alignment: .center)

                HStack {
                    Spacer(minLength: 0)
                    Button("Delete All", systemImage: "trash") {
                        isConfirmingDeleteAll = true
                    }
                    .buttonStyle(SettingsButtonStyle())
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
