import Observation
import SwiftUI

struct MossVoiceSectionView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                MossSettingsFormSection(title: "Speech Output") {
                    MossSettingsFormRow(
                        title: "Speak Responses",
                        subtitle: "Reads the final reply aloud using the system default voice. Responses over 300 characters are skipped."
                    ) {
                        Toggle("", isOn: $viewModel.voiceSpeakEnabled)
                            .labelsHidden()
                    }

                    MossSettingsFormRow(
                        title: "Speaking Rate",
                        subtitle: "Adjust how fast the voice reads responses."
                    ) {
                        VStack(alignment: .trailing, spacing: 4) {
                            HStack {
                                Text("Slow")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)

                                Slider(value: $viewModel.voiceSpeakRate, in: 0.1...1.0, step: 0.05)
                                    .frame(width: 150)

                                Text("Fast")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Text(rateLabel)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .opacity(viewModel.voiceSpeakEnabled ? 1 : 0.4)
                    .disabled(!viewModel.voiceSpeakEnabled)
                }

                MossSettingsFormSection {
                    MossSettingsInlineFormRow {
                        HStack {
                            if viewModel.previewSynthesis.isSpeaking {
                                Button("Stop", systemImage: "stop.fill", action: viewModel.stopVoice)
                            } else {
                                Button("Test Voice", systemImage: "speaker.wave.2", action: viewModel.testVoice)
                                    .disabled(!viewModel.voiceSpeakEnabled)
                            }

                            Spacer()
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

    private var rateLabel: String {
        String(format: "%.2f×", viewModel.voiceSpeakRate / 0.5)
    }
}
