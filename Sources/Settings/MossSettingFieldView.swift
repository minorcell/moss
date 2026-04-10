import SwiftUI

struct MossSettingFieldView: View {
    let title: String
    let subtitle: String?
    @Binding var text: String
    let placeholder: String

    init(
        title: String,
        subtitle: String? = nil,
        text: Binding<String>,
        placeholder: String = ""
    ) {
        self.title = title
        self.subtitle = subtitle
        self._text = text
        self.placeholder = placeholder
    }

    var body: some View {
        MossSettingsFormRow(title: title, subtitle: subtitle) {
            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 200)
        }
    }
}
