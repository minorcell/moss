import Observation
import SwiftUI

struct MossProviderSectionView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        HStack(spacing: 14) {
            MossSettingsPanel(cornerRadius: 16, backgroundOpacity: 0.06) {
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
                                MossProviderListRowView(provider: provider, viewModel: viewModel)
                            }
                        }
                    }
                    .scrollIndicators(.visible)
                }
                .padding(16)
            }
            .frame(width: 232)

            MossSettingsPanel(cornerRadius: 16, backgroundOpacity: 0.06) {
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

                            MossSettingFieldView(
                                title: "Name",
                                text: $viewModel.providerName,
                                placeholder: "OpenAI-Compatible"
                            )
                            MossSettingFieldView(
                                title: "Base URL",
                                text: $viewModel.baseURL,
                                placeholder: "https://api.deepseek.com/v1"
                            )
                            MossSettingFieldView(
                                title: "API Key Env Var",
                                text: $viewModel.envAPIKey,
                                placeholder: "DEEPSEEK_API_KEY"
                            )
                            MossSettingFieldView(
                                title: "Model ID",
                                text: $viewModel.modelID,
                                placeholder: "deepseek-chat"
                            )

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
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
