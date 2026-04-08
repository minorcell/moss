import Foundation

enum AgentOrchestratorEvent: Sendable {
    case stateChanged(AgentRunState, detail: String)
    case step(AgentStepRecord)
    case approvalRequested(AgentPendingApproval)
    case approvalResolved(approvalID: UUID, approved: Bool)
    case toolInvocation(
        call: AgentToolCall,
        sideEffectLevel: AgentSideEffectLevel,
        success: Bool,
        resultText: String?,
        errorText: String?,
        latencyMS: Int?
    )
    case completed(message: String)
    case failed(message: String)
}
