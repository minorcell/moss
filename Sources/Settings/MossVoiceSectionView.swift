import Observation
import SwiftUI

struct MossVoiceSectionView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        MossSettingsPanel(cornerRadius: 18, backgroundOpacity: 0.06) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Speech Output")
                        .font(.headline)
                        .foregroundStyle(.white)

                    MossSettingsToggleControl(
                        title: "Speak Responses",
                        subtitle: "Moss reads the final reply aloud. Responses longer than 300 characters are skipped.",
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

                                Slider(
                                    value: $viewModel.voiceSpeakRate,
                                    in: 0.1...1.0,
                                    step: 0.05
                                )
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
                }
                .padding(20)
            }
        }
    }

    private var rateLabel: String {
        String(format: "%.2f×", viewModel.voiceSpeakRate / 0.5)
    }
}
