import Observation
import SwiftUI

struct MossSettingsView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                MossSettingsHeaderView(viewModel: viewModel)
                MossSettingsSectionPickerView(viewModel: viewModel)

                Group {
                    switch viewModel.selectedSection {
                    case .provider:
                        MossProviderSectionView(viewModel: viewModel)
                    case .appearance:
                        MossAppearanceSectionView(viewModel: viewModel)
                    case .sessions:
                        MossSessionsSectionView(viewModel: viewModel)
                    case .voice:
                        MossVoiceSectionView(viewModel: viewModel)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(24)
        }
        .frame(minWidth: 760, minHeight: 540)
    }
}
