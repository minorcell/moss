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
            MossSettingsPanel(cornerRadius: 10, backgroundOpacity: isSelected ? 0.16 : 0.08) {
                HStack(spacing: 8) {
                    Image(systemName: isCurrent ? "checkmark.circle.fill" : "circle")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(isCurrent ? 0.88 : 0.42))
                    Text(provider.displayName)
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 10)
            }
        }
        .buttonStyle(.plain)
    }
}
