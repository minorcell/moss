import Foundation

struct AgentRuntimeConfiguration: Sendable {
    let maxSteps: Int
    let stepTimeoutSeconds: Int
    let approvalPolicy: AgentApprovalPolicy

    static let `default` = AgentRuntimeConfiguration(
        maxSteps: 6,
        stepTimeoutSeconds: 40,
        approvalPolicy: .requireForAnySideEffect
    )

    var clampedMaxSteps: Int {
        max(1, min(maxSteps, 16))
    }

    var clampedStepTimeoutSeconds: Int {
        max(10, min(stepTimeoutSeconds, 300))
    }
}
