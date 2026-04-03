import SwiftUI

struct ExpandedWelcomeView: View {
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            MossLogoMark(size: 14)
                .foregroundStyle(.white.opacity(0.9))

            VStack(alignment: .leading, spacing: 2) {
                Text("Hi~")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.95))
                Text("I am here whenever you need me.")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.62))
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
    }
}
