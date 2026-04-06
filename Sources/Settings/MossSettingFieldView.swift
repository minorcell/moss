import SwiftUI

struct MossSettingFieldView: View {
    let title: String
    @Binding var text: String
    let placeholder: String

    var body: some View {
        MossSettingsLabeledControl(title: title) {
            MossSettingsPanel {
                TextField(placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .foregroundStyle(.white)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
            }
        }
    }
}
