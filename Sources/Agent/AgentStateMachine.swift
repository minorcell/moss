import Foundation

struct AgentStateMachine: Sendable {
    private(set) var state: AgentRunState = .idle

    mutating func transition(to target: AgentRunState) -> Bool {
        guard canTransition(to: target) else {
            return false
        }

        state = target
        return true
    }

    mutating func reset() {
        state = .idle
    }

    private func canTransition(to target: AgentRunState) -> Bool {
        if state == target {
            return true
        }

        switch (state, target) {
        case (.idle, .planning),
             (.planning, .executing),
             (.planning, .completed),
             (.planning, .failed),
             (.planning, .cancelled),
             (.executing, .planning),
             (.executing, .waitingApproval),
             (.executing, .completed),
             (.executing, .failed),
             (.executing, .cancelled),
             (.waitingApproval, .executing),
             (.waitingApproval, .failed),
             (.waitingApproval, .cancelled),
             (.failed, .planning),
             (.cancelled, .planning),
             (.completed, .planning):
            return true
        default:
            return false
        }
    }
}
