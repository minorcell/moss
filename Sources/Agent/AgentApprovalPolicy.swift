import Foundation

enum AgentApprovalPolicy: String, Codable, Sendable {
    case requireForAnySideEffect

    var displayName: String {
        switch self {
        case .requireForAnySideEffect:
            return "Require Approval For Side Effects"
        }
    }
}
