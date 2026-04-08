import Observation
import SwiftUI

struct MossVoiceSectionView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        MossSettingsPanel(cornerRadius: 18, backgroundOpacity: 0.06) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Speech Output")
                    .font(.headline)
                    .foregroundStyle(.white)

                MossSettingsToggleControl(
                    title: "Speak Responses",
                    subtitle: "Reads the final reply aloud using the system default voice. Responses over 300 characters are skipped.",
                    isOn: $viewModel.voiceSpeakEnabled
                )

                MossSettingsLabeledControl(title: "Speaking Rate") {
                    MossSettingsPanel {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Spacer(minLength: 0)
                                Text(rateLabel)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                            Slider(value: $viewModel.voiceSpeakRate, in: 0.1...1.0, step: 0.05)
                                .tint(.white.opacity(0.7))
                            HStack {
                                Text("Slow")
                                Spacer()
                                Text("Fast")
                            }
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.45))
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 12)
                    }
                }
                .disabled(!viewModel.voiceSpeakEnabled)
                .opacity(viewModel.voiceSpeakEnabled ? 1 : 0.4)

                HStack(spacing: 10) {
                    if viewModel.previewSynthesis.isSpeaking {
                        Button("Stop", systemImage: "stop.fill") {
                            viewModel.stopVoice()
                        }
                        .buttonStyle(SettingsButtonStyle())
                    } else {
                        Button("Test Voice", systemImage: "speaker.wave.2") {
                            viewModel.testVoice()
                        }
                        .buttonStyle(SettingsButtonStyle())
                        .disabled(!viewModel.voiceSpeakEnabled)
                    }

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
            .padding(20)
        }
    }

    private var rateLabel: String {
        String(format: "%.2f×", viewModel.voiceSpeakRate / 0.5)
    }
}
