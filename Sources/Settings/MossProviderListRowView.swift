import Observation
import SwiftUI

struct MossProviderListRowView: View {
    let provider: EditableProvider
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        let isSelected = provider.id == viewModel.selectedProviderID
        let isCurrent = provider.id == viewModel.currentProviderID

        Button {
            viewModel.selectProvider(provider.id)
        } label: {
            HStack(spacing: 8) {
                if isCurrent {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.blue)
                }

                Text(provider.displayName)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer()

                if isSelected {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(isSelected ? Color.blue.opacity(0.12) : Color.clear)
        }
        .buttonStyle(.plain)
    }
}
