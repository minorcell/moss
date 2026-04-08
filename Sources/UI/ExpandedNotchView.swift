import Observation
import SwiftUI

struct ExpandedNotchView: View {
    @Bindable var model: AgentSessionModel
    let onSend: () -> Void

    @FocusState private var isInputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if model.currentTurn == nil, model.isLoading == false {
                        ExpandedWelcomeView()
                    } else {
                        AgentTaskOverviewView(model: model)

                        if let approval = model.pendingApproval {
                            AgentApprovalCardView(model: model, approval: approval)
                        }
                    }

                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(minHeight: 150, maxHeight: 220)

            if model.runState == .failed || model.runState == .cancelled {
                AgentRuntimeControlBarView(model: model)
            }

            ExpandedComposerView(
                model: model,
                onSend: onSend,
                focusBinding: $isInputFocused
            )
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.top, 24)
        .padding(.bottom, 6)
        .frame(width: 580)
        .background(.black)
        .clipShape(.rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
        .environment(\.colorScheme, .dark)
        .overlay(alignment: .top) {
            ExpandedNotchHeaderView(model: model)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .offset(y: -24)
        }
        .onAppear {
            requestInputFocus()
        }
        .onChange(of: model.focusRequestToken) { _, _ in
            requestInputFocus()
        }
    }

    private func requestInputFocus() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(70))
            isInputFocused = true
        }
    }
}
