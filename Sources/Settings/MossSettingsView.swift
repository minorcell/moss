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
                header
                sectionPicker

                Group {
                    if viewModel.selectedSection == .provider {
                        providerSection
                    } else if viewModel.selectedSection == .appearance {
                        appearanceSection
                    } else {
                        sessionsSection
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(24)
        }
        .frame(minWidth: 760, minHeight: 540)
        .confirmationDialog(
            "Delete all sessions?",
            isPresented: $isConfirmingDeleteAll,
            titleVisibility: .visible
        ) {
            Button("Delete All", role: .destructive) {
                viewModel.deleteAllSessions()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Moss Settings")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("Manage providers, choose current provider, and control session records.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }

            Spacer(minLength: 0)

            Image(systemName: viewModel.operationStatus.symbolName)
                .font(.headline)
                .foregroundStyle(.white.opacity(viewModel.operationStatus.opacity))
                .help(viewModel.operationHint)
                .accessibilityLabel(viewModel.operationHint)
        }
    }

    private var sectionPicker: some View {
        HStack(spacing: 8) {
            ForEach(MossSettingsViewModel.Section.allCases) { section in
                Button(section.rawValue) {
                    viewModel.selectedSection = section
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(viewModel.selectedSection == section ? 0.95 : 0.7))
                .padding(.vertical, 8)
                .padding(.horizontal, 14)
                .background(viewModel.selectedSection == section ? .white.opacity(0.16) : .white.opacity(0.08))
                .clipShape(.capsule)
            }
        }
    }

    private var providerSection: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Providers")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer(minLength: 0)
                    Button("Add", systemImage: "plus") {
                        viewModel.addProvider()
                    }
                    .buttonStyle(SettingsButtonStyle())
                }

                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.providers) { provider in
                            providerListRow(provider)
                        }
                    }
                }
                .scrollIndicators(.visible)
            }
            .frame(width: 232)
            .padding(16)
            .background(.white.opacity(0.06))
            .clipShape(.rect(cornerRadius: 16))

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if viewModel.selectedProvider != nil {
                        HStack {
                            Text("Provider Details")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Spacer(minLength: 0)
                            if viewModel.isSelectedProviderCurrent {
                                Label("Current", systemImage: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.78))
                            }
                        }

                        SettingField(title: "Name", text: $viewModel.providerName, placeholder: "OpenAI-Compatible")
                        SettingField(title: "Base URL", text: $viewModel.baseURL, placeholder: "https://api.deepseek.com/v1")
                        SettingField(title: "API Key Env Var", text: $viewModel.envAPIKey, placeholder: "DEEPSEEK_API_KEY")
                        SettingField(title: "Model ID", text: $viewModel.modelID, placeholder: "deepseek-chat")

                        HStack(spacing: 10) {
                            Button(
                                viewModel.isSelectedProviderCurrent ? "Current Provider" : "Set Current",
                                systemImage: viewModel.isSelectedProviderCurrent ? "checkmark.circle.fill" : "checkmark.circle"
                            ) {
                                viewModel.setSelectedAsCurrentProvider()
                            }
                            .buttonStyle(SettingsButtonStyle())
                            .disabled(viewModel.selectedProvider == nil || viewModel.isSelectedProviderCurrent)

                            Button("Remove", systemImage: "trash") {
                                viewModel.removeSelectedProvider()
                            }
                            .buttonStyle(SettingsButtonStyle())
                            .disabled(viewModel.canRemoveProvider == false)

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
                    } else {
                        Text("Add a provider to begin.")
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(18)
            }
            .scrollIndicators(.visible)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.white.opacity(0.06))
            .clipShape(.rect(cornerRadius: 16))
        }
    }

    private var appearanceSection: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Compact Notch")
                    .font(.headline)
                    .foregroundStyle(.white)

                compactStatusPicker
                compactWidthControl
                keyboardTriggerModePicker
                keyboardTriggerTimingPicker

                appearanceToggle(
                    title: "Show Left Logo",
                    subtitle: "Display the logo on the compact leading side.",
                    isOn: $viewModel.compactShowLeadingLogo
                )

                appearanceToggle(
                    title: "Show Status Icon",
                    subtitle: "Display icon before compact status text on the right side.",
                    isOn: $viewModel.compactShowStatusIcon
                )

                HStack(spacing: 10) {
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
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(18)
        }
        .scrollIndicators(.visible)
        .background(.white.opacity(0.06))
        .clipShape(.rect(cornerRadius: 18))
    }

    private func providerListRow(_ provider: EditableProvider) -> some View {
        let isSelected = provider.id == viewModel.selectedProviderID
        let isCurrent = provider.id == viewModel.currentProviderID

        return Button {
            viewModel.selectProvider(provider.id)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isCurrent ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(isCurrent ? 0.88 : 0.42))
                Text(provider.displayName)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 10)
            .background(isSelected ? .white.opacity(0.16) : .white.opacity(0.08))
            .clipShape(.rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private var sessionsSection: some View {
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
                Button("Delete All", systemImage: "trash") {
                    isConfirmingDeleteAll = true
                }
                .buttonStyle(SettingsButtonStyle())
            }
        }
        .padding(18)
        .background(.white.opacity(0.06))
        .clipShape(.rect(cornerRadius: 18))
    }

    private var compactStatusPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Compact Right Status")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.66))

            Picker("Compact Right Status", selection: $viewModel.compactStatusOption) {
                ForEach(CompactSystemStatusOption.allCases) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .tint(.white.opacity(0.9))
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(.white.opacity(0.08))
            .clipShape(.rect(cornerRadius: 12))
        }
    }

    private var compactWidthControl: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Compact Side Width")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.66))
                Spacer(minLength: 0)
                Text("\(Int(viewModel.compactSideWidth.rounded()))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
            }

            Slider(
                value: $viewModel.compactSideWidth,
                in: Double(CompactNotchLayout.minSideWidth)...Double(CompactNotchLayout.maxSideWidth),
                step: 1
            )
            .tint(.white.opacity(0.82))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.white.opacity(0.08))
        .clipShape(.rect(cornerRadius: 12))
    }

    private var keyboardTriggerModePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Keyboard Trigger")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.66))

            Picker("Keyboard Trigger", selection: $viewModel.keyboardTriggerMode) {
                ForEach(KeyboardTriggerMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .tint(.white.opacity(0.9))
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(.white.opacity(0.08))
            .clipShape(.rect(cornerRadius: 12))
        }
    }

    private var keyboardTriggerTimingPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Trigger Hold Duration")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.66))

            Picker("Trigger Hold Duration", selection: $viewModel.keyboardTriggerTiming) {
                ForEach(KeyboardTriggerTiming.allCases) { timing in
                    Text(timing.displayName).tag(timing)
                }
            }
            .pickerStyle(.segmented)
            .tint(.white.opacity(0.85))
            .disabled(viewModel.keyboardTriggerMode == .disabled)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.white.opacity(0.08))
        .clipShape(.rect(cornerRadius: 12))
    }

    private func appearanceToggle(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: isOn) {
                Text(title)
                    .foregroundStyle(.white)
            }
            .toggleStyle(.switch)
            .tint(.white.opacity(0.7))

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.58))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(.white.opacity(0.08))
        .clipShape(.rect(cornerRadius: 12))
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

            Button("Delete", systemImage: "trash") {
                viewModel.deleteSession(file)
            }
            .buttonStyle(SettingsButtonStyle())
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
