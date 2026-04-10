import Observation
import SwiftUI

struct MossProviderSectionView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                MossSettingsFormSection(title: "Providers") {
                    ForEach(viewModel.providers) { provider in
                        MossProviderListRowView(provider: provider, viewModel: viewModel)
                    }

                    MossSettingsInlineFormRow {
                        Button("Add Provider", systemImage: "plus", action: viewModel.addProvider)
                            .buttonStyle(.bordered)
                    }
                }

                if viewModel.selectedProvider != nil {
                    MossSettingsFormSection(title: "Provider Details") {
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

                        MossSettingsInlineFormRow {
                            HStack {
                                if viewModel.isSelectedProviderCurrent {
                                    Label(
                                        "Current Provider",
                                        systemImage: "checkmark.circle.fill"
                                    )
                                    .foregroundStyle(.secondary)
                                } else {
                                    Button {
                                        viewModel.setSelectedAsCurrentProvider()
                                    } label: {
                                        Label(
                                            "Set Current",
                                            systemImage: "checkmark.circle"
                                        )
                                    }
                                    .buttonStyle(.borderedProminent)
                                }

                                Button("Remove", systemImage: "trash", action: viewModel.removeSelectedProvider)
                                    .buttonStyle(.bordered)
                                    .tint(.red)
                                    .disabled(!viewModel.canRemoveProvider)

                                Spacer()
                            }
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
    }
}
