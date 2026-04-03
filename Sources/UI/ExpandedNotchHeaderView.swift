import SwiftUI

struct ExpandedNotchHeaderView: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.9))

            Spacer(minLength: 0)
        }
    }
}
