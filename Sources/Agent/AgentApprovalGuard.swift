import Foundation

struct AgentApprovalGuard: Sendable {
    let policy: AgentApprovalPolicy

    func requiresApproval(for level: AgentSideEffectLevel) -> Bool {
        switch policy {
        case .requireForAnySideEffect:
            return level != .readOnly
        }
    }
}
