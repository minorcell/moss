import Observation
import SwiftUI

struct MossAppearanceSectionView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        MossSettingsPanel(cornerRadius: 18, backgroundOpacity: 0.06) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Compact Notch")
                        .font(.headline)
                        .foregroundStyle(.white)

                    MossSettingsLabeledControl(title: "Compact Right Status") {
                        MossSettingsPanel {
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
                        }
                    }

                    MossSettingsLabeledControl(title: "Compact Side Width") {
                        MossSettingsPanel {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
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
                        }
                    }

                    MossSettingsLabeledControl(title: "Keyboard Trigger") {
                        MossSettingsPanel {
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
                        }
                    }

                    MossSettingsLabeledControl(title: "Trigger Hold Duration") {
                        MossSettingsPanel {
                            Picker("Trigger Hold Duration", selection: $viewModel.keyboardTriggerTiming) {
                                ForEach(KeyboardTriggerTiming.allCases) { timing in
                                    Text(timing.displayName).tag(timing)
                                }
                            }
                            .pickerStyle(.segmented)
                            .tint(.white.opacity(0.85))
                            .disabled(viewModel.keyboardTriggerMode == .disabled)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 12)
                        }
                    }

                    MossSettingsToggleControl(
                        title: "Show Left Logo",
                        subtitle: "Display the logo on the compact leading side.",
                        isOn: $viewModel.compactShowLeadingLogo
                    )

                    MossSettingsToggleControl(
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
        }
    }
}
