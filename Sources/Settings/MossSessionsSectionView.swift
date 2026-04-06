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
                    Text("\(viewModel.sessionFiles.count)")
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

                if viewModel.sessionFiles.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No session records yet.")
                            .foregroundStyle(.white.opacity(0.76))
                        Text("SQLite path: ~/.moss/storage.sqlite3")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .frame(maxWidth: .infinity, minHeight: 220, alignment: .center)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(viewModel.sessionFiles) { file in
                                MossSessionRowView(file: file, viewModel: viewModel)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.visible)
                    .frame(maxHeight: .infinity)
                }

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
