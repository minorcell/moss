import Foundation

struct AgentApprovalGuard: Sendable {
    let policy: AgentApprovalPolicy

    func requiresApproval(for level: AgentSideEffectLevel) -> Bool {
        switch policy {
        case .allow:
            return false
        case .requireForAnySideEffect:
            return level != .readOnly
        }
    }
}
