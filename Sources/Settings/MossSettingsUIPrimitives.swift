import SwiftUI

// MARK: - Form Section Card

struct MossSettingsFormSection<Content: View>: View {
    private let content: Content
    private let title: String?

    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title)
                    .font(.headline)
                    .padding(.horizontal)
                    .padding(.top)
                    .padding(.bottom, 4)
            }

            VStack(spacing: 1) {
                content
            }
            .background(Color.primary.opacity(0.04))
            .clipShape(.rect(cornerRadius: 12))
        }
    }
}

// MARK: - Form Row

struct MossSettingsFormRow<Content: View>: View {
    private let title: String
    private let subtitle: String?
    private let content: Content

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(.primary)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 16)

            content
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.02))
    }
}

// MARK: - Inline Form Row (for controls that need full width)

struct MossSettingsInlineFormRow<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(Color.primary.opacity(0.02))
    }
}

// MARK: - Settings Action Bar

struct MossSettingsActionBar: View {
    let onSave: () -> Void
    let onReload: () -> Void
    let saveButtonSymbolName: String

    var body: some View {
        HStack {
            Spacer()

            Button("Reload", systemImage: "arrow.clockwise", action: onReload)

            Button("Save", systemImage: saveButtonSymbolName, action: onSave)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("s", modifiers: .command)
        }
        .padding(.top, 8)
    }
}
