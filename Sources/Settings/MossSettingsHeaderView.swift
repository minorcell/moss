import Observation
import SwiftUI

struct MossSettingsHeaderView: View {
    @Bindable var viewModel: MossSettingsViewModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Moss Settings")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("Manage providers, choose current provider, and control session records.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }

            Spacer(minLength: 0)

            Image(systemName: viewModel.operationStatus.symbolName)
                .font(.headline)
                .foregroundStyle(.white.opacity(viewModel.operationStatus.opacity))
                .help(viewModel.operationHint)
                .accessibilityLabel(viewModel.operationHint)
        }
    }
}
