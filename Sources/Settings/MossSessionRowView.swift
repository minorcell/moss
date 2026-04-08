import SwiftUI

struct MossSessionRowView: View {
    let file: SessionFileRecord

    var body: some View {
        MossSettingsPanel {
            HStack(spacing: 10) {
                Text(file.label)
                    .font(.callout.monospaced())
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
        }
    }
}
