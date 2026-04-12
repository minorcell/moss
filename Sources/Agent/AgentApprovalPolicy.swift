import Foundation

enum AgentApprovalPolicy: String, Codable, Sendable {
    case allow
    case requireForAnySideEffect

    var displayName: String {
        switch self {
        case .allow:
            return "Allow All (No Approval)"
        case .requireForAnySideEffect:
            return "Require Approval For Side Effects"
        }
    }
}
