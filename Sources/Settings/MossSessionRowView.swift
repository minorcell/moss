import Observation
import SwiftUI

struct MossSessionRowView: View {
    let file: SessionFileRecord
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        MossSettingsPanel {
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
        }
    }
}
