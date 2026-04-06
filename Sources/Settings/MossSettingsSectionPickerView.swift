import Observation
import SwiftUI

struct MossSettingsSectionPickerView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        HStack(spacing: 8) {
            ForEach(MossSettingsViewModel.Section.allCases) { section in
                Button(section.rawValue) {
                    viewModel.selectedSection = section
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(viewModel.selectedSection == section ? 0.95 : 0.7))
                .padding(.vertical, 8)
                .padding(.horizontal, 14)
                .background(viewModel.selectedSection == section ? .white.opacity(0.16) : .white.opacity(0.08))
                .clipShape(.capsule)
            }
        }
    }
}
