import Observation
import SwiftUI

struct MossSettingsView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        NavigationSplitView {
            List(
                MossSettingsViewModel.Section.allCases,
                selection: $viewModel.selectedSection
            ) { section in
                Label(section.displayName, systemImage: section.symbolName)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            detailView
                .navigationSplitViewColumnWidth(min: 480, ideal: 560)
        }
        .navigationTitle(viewModel.selectedSection.displayName)
        .frame(minWidth: 760, minHeight: 540)
    }

    @ViewBuilder
    private var detailView: some View {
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
}
