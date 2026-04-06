import SwiftUI

struct MossSettingsPanel<Content: View>: View {
    let cornerRadius: CGFloat
    let backgroundOpacity: Double
    private let content: Content

    init(
        cornerRadius: CGFloat = 12,
        backgroundOpacity: Double = 0.08,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.backgroundOpacity = backgroundOpacity
        self.content = content()
    }

    var body: some View {
        content
            .background(.white.opacity(backgroundOpacity))
            .clipShape(.rect(cornerRadius: cornerRadius))
    }
}

struct MossSettingsLabeledControl<Content: View>: View {
    let title: String
    private let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.66))
            content
        }
    }
}

struct MossSettingsToggleControl: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        MossSettingsPanel {
            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: $isOn) {
                    Text(title)
                        .foregroundStyle(.white)
                }
                .toggleStyle(.switch)
                .tint(.white.opacity(0.7))

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.58))
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
        }
    }
}
