import XCTest
@testable import moss

final class AgentStateMachineTests: XCTestCase {
    func testPlanningExecutionCompletionTransitions() {
        var machine = AgentStateMachine()

        XCTAssertTrue(machine.transition(to: .planning))
        XCTAssertTrue(machine.transition(to: .executing))
        XCTAssertTrue(machine.transition(to: .completed))
    }

    func testPlanningCanCompleteWithoutToolExecution() {
        var machine = AgentStateMachine()

        XCTAssertTrue(machine.transition(to: .planning))
        XCTAssertTrue(machine.transition(to: .completed))
    }

    func testWaitingApprovalCanReturnToExecuting() {
        var machine = AgentStateMachine()

        XCTAssertTrue(machine.transition(to: .planning))
        XCTAssertTrue(machine.transition(to: .executing))
        XCTAssertTrue(machine.transition(to: .waitingApproval))
        XCTAssertTrue(machine.transition(to: .executing))
    }

    func testInvalidTransitionFromIdleToCompletedIsRejected() {
        var machine = AgentStateMachine()

        XCTAssertFalse(machine.transition(to: .completed))
        XCTAssertEqual(machine.state, .idle)
    }

    func testFailedAndCancelledCanResumePlanning() {
        var failedMachine = AgentStateMachine()
        XCTAssertTrue(failedMachine.transition(to: .planning))
        XCTAssertTrue(failedMachine.transition(to: .failed))
        XCTAssertTrue(failedMachine.transition(to: .planning))

        var cancelledMachine = AgentStateMachine()
        XCTAssertTrue(cancelledMachine.transition(to: .planning))
        XCTAssertTrue(cancelledMachine.transition(to: .cancelled))
        XCTAssertTrue(cancelledMachine.transition(to: .planning))
    }
}
