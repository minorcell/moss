import XCTest
@testable import moss

final class AgentApprovalGuardTests: XCTestCase {
    func testReadOnlyDoesNotRequireApproval() {
        let guardrail = AgentApprovalGuard(policy: .requireForAnySideEffect)
        XCTAssertFalse(guardrail.requiresApproval(for: .readOnly))
    }

    func testLocalWriteRequiresApproval() {
        let guardrail = AgentApprovalGuard(policy: .requireForAnySideEffect)
        XCTAssertTrue(guardrail.requiresApproval(for: .localWrite))
    }

    func testExternalActionRequiresApproval() {
        let guardrail = AgentApprovalGuard(policy: .requireForAnySideEffect)
        XCTAssertTrue(guardrail.requiresApproval(for: .externalAction))
    }
}
