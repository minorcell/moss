import Observation
import SwiftUI

struct MossAppearanceSectionView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                MossSettingsFormSection(title: "Compact Notch") {
                    MossSettingsFormRow(
                        title: "Compact Right Status",
                        subtitle: "Choose what to display on the right side of the compact notch."
                    ) {
                        Picker("Compact Right Status", selection: $viewModel.compactStatusOption) {
                            ForEach(CompactSystemStatusOption.allCases) { option in
                                Text(option.displayName).tag(option)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 200)
                    }

                    MossSettingsFormRow(
                        title: "Compact Side Width",
                        subtitle: "Adjust the width of the compact notch sides."
                    ) {
                        VStack(alignment: .trailing, spacing: 4) {
                            Slider(
                                value: $viewModel.compactSideWidth,
                                in: Double(CompactNotchLayout.minSideWidth)...Double(CompactNotchLayout.maxSideWidth),
                                step: 1
                            )
                            .frame(width: 150)

                            Text("\(Int(viewModel.compactSideWidth.rounded()))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }

                    MossSettingsFormRow(
                        title: "Show Left Logo",
                        subtitle: "Display the logo on the compact leading side."
                    ) {
                        Toggle("", isOn: $viewModel.compactShowLeadingLogo)
                            .labelsHidden()
                    }

                    MossSettingsFormRow(
                        title: "Show Status Icon",
                        subtitle: "Display icon before compact status text on the right side."
                    ) {
                        Toggle("", isOn: $viewModel.compactShowStatusIcon)
                            .labelsHidden()
                    }
                }

                MossSettingsFormSection(title: "Keyboard Trigger") {
                    MossSettingsFormRow(
                        title: "Keyboard Trigger Mode",
                        subtitle: "Choose how to trigger the keyboard activation."
                    ) {
                        Picker("Keyboard Trigger", selection: $viewModel.keyboardTriggerMode) {
                            ForEach(KeyboardTriggerMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 200)
                    }

                    MossSettingsFormRow(
                        title: "Trigger Hold Duration",
                        subtitle: "How long to hold the trigger before activation."
                    ) {
                        Picker("Trigger Hold Duration", selection: $viewModel.keyboardTriggerTiming) {
                            ForEach(KeyboardTriggerTiming.allCases) { timing in
                                Text(timing.displayName).tag(timing)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 250)
                        .disabled(viewModel.keyboardTriggerMode == .disabled)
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
