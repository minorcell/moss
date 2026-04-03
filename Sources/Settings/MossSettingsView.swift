import Observation
import SwiftUI

struct MossSettingsView: View {
    @Bindable var viewModel: MossSettingsViewModel
    @State private var isConfirmingDeleteAll = false

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                titleView
                sectionPicker

                Group {
                    if viewModel.selectedSection == .provider {
                        providerSection
                    } else {
                        sessionsSection
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                if let statusMessage = viewModel.statusMessage?.trimmedNonEmpty {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.74))
                }
            }
            .padding(24)
        }
        .frame(minWidth: 700, minHeight: 500)
        .confirmationDialog(
            "Delete all session files?",
            isPresented: $isConfirmingDeleteAll,
            titleVisibility: .visible
        ) {
            Button("Delete All", role: .destructive) {
                viewModel.deleteAllSessions()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var titleView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Moss Settings")
                .font(.title2.bold())
                .foregroundStyle(.white)
            Text("Configure your provider and manage session files.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
        }
    }

    private var sectionPicker: some View {
        HStack(spacing: 8) {
            ForEach(MossSettingsViewModel.Section.allCases) { section in
                Button(section.rawValue) {
                    viewModel.selectedSection = section
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(viewModel.selectedSection == section ? 0.95 : 0.68))
                .padding(.vertical, 8)
                .padding(.horizontal, 14)
                .background(viewModel.selectedSection == section ? .white.opacity(0.16) : .white.opacity(0.08))
                .clipShape(.capsule)
            }
        }
    }

    private var providerSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingField(title: "Provider ID", text: $viewModel.providerID, placeholder: "openai-compatible")
            SettingField(title: "Provider Name", text: $viewModel.providerName, placeholder: "OpenAI-Compatible Gateway")
            SettingField(title: "Base URL", text: $viewModel.baseURL, placeholder: "https://api.example.com/v1")
            SettingField(title: "API Key Env Var", text: $viewModel.envAPIKey, placeholder: "OPENAI_API_KEY")
            SettingField(title: "Model ID", text: $viewModel.modelID, placeholder: "gpt-5.4-mini")

            HStack(spacing: 10) {
                Button("Reload") {
                    viewModel.reloadAll()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.85))
                .padding(.vertical, 8)
                .padding(.horizontal, 14)
                .background(.white.opacity(0.1))
                .clipShape(.capsule)

                Spacer(minLength: 0)

                Button("Save Configuration") {
                    viewModel.saveConfiguration()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .padding(.vertical, 8)
                .padding(.horizontal, 16)
                .background(.white.opacity(0.2))
                .clipShape(.capsule)
            }
        }
        .padding(18)
        .background(.white.opacity(0.06))
        .clipShape(.rect(cornerRadius: 18))
    }

    private var sessionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("Session Files")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("\(viewModel.sessionFiles.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))

                Spacer(minLength: 0)

                Button("Reveal in Finder") {
                    viewModel.revealSessionsInFinder()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.84))

                Button("Refresh") {
                    viewModel.reloadSessions()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.84))
            }

            if viewModel.sessionFiles.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No session files yet.")
                        .foregroundStyle(.white.opacity(0.76))
                    Text("Logs are written to ~/.moss/sessions/<yyyy-mm-dd>.jsonl")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, minHeight: 220, alignment: .center)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.sessionFiles) { file in
                            sessionRow(file)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.visible)
                .frame(maxHeight: .infinity)
            }

            HStack {
                Spacer(minLength: 0)
                Button("Delete All Sessions") {
                    isConfirmingDeleteAll = true
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.88))
                .padding(.vertical, 8)
                .padding(.horizontal, 14)
                .background(.white.opacity(0.1))
                .clipShape(.capsule)
            }
        }
        .padding(18)
        .background(.white.opacity(0.06))
        .clipShape(.rect(cornerRadius: 18))
    }

    private func sessionRow(_ file: SessionFileRecord) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(file.fileName)
                    .font(.callout.monospaced())
                    .foregroundStyle(.white)
                Text("\(file.detailsLabel) · \(file.modifiedLabel)")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
            }

            Spacer(minLength: 0)

            Button("Delete") {
                viewModel.deleteSession(file)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.82))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.white.opacity(0.08))
        .clipShape(.rect(cornerRadius: 12))
    }
}

private struct SettingField: View {
    let title: String
    @Binding var text: String
    let placeholder: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.66))
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(.white.opacity(0.08))
                .clipShape(.rect(cornerRadius: 12))
        }
    }
}
