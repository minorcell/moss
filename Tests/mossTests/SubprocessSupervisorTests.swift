import XCTest
@testable import moss

final class SubprocessSupervisorTests: XCTestCase {
    func testRunCapturesOutput() async throws {
        let supervisor = SubprocessSupervisor()
        let result = try await supervisor.run(
            SubprocessRequest(
                executable: "/bin/sh",
                arguments: ["-c", "printf 'out'; printf 'err' 1>&2"],
                scope: .tooling
            )
        )

        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.stdout, "out")
        XCTAssertEqual(result.stderr, "err")
    }

    func testCancellingRunTerminatesProcess() async throws {
        let supervisor = SubprocessSupervisor()

        let task = Task {
            try await supervisor.run(
                SubprocessRequest(
                    executable: "/bin/sh",
                    arguments: ["-c", "sleep 5"],
                    scope: .tooling
                )
            )
        }

        try await Task.sleep(for: .milliseconds(120))
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            // expected
        }

        try await waitUntilRunningCount(
            supervisor: supervisor,
            expectedCount: 0,
            timeout: .seconds(2)
        )
    }

    func testTerminateScopeOnlyStopsMatchedProcesses() async throws {
        let supervisor = SubprocessSupervisor()

        _ = try await supervisor.start(
            SubprocessRequest(
                executable: "/bin/sh",
                arguments: ["-c", "sleep 5"],
                scope: .voicePlayback,
                captureOutput: false
            )
        )

        _ = try await supervisor.start(
            SubprocessRequest(
                executable: "/bin/sh",
                arguments: ["-c", "sleep 5"],
                scope: .tooling,
                captureOutput: false
            )
        )

        try await waitUntilRunningCount(
            supervisor: supervisor,
            expectedCount: 2,
            timeout: .seconds(2)
        )

        await supervisor.terminate(scope: .voicePlayback, policy: .immediateKill)

        try await waitUntilRunningCount(
            supervisor: supervisor,
            expectedCount: 1,
            timeout: .seconds(2)
        )

        let remaining = await supervisor.runningSnapshot()
        XCTAssertEqual(remaining.first?.scope, .tooling)

        await supervisor.terminateAll(policy: .immediateKill)
        try await waitUntilRunningCount(
            supervisor: supervisor,
            expectedCount: 0,
            timeout: .seconds(2)
        )
    }

    func testRunTruncatesLargeCapturedOutput() async throws {
        let supervisor = SubprocessSupervisor()
        let result = try await supervisor.run(
            SubprocessRequest(
                executable: "/bin/sh",
                arguments: ["-c", "yes x | head -c 1200000"],
                scope: .tooling
            )
        )

        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.stdout.contains("[truncated"))
        XCTAssertTrue(result.stdout.count < 1_300_000)
        XCTAssertTrue(result.stderr.isEmpty)
    }

    private func waitUntilRunningCount(
        supervisor: SubprocessSupervisor,
        expectedCount: Int,
        timeout: Duration
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout

        while clock.now < deadline {
            let count = (await supervisor.runningSnapshot()).count
            if count == expectedCount {
                return
            }

            try await Task.sleep(for: .milliseconds(30))
        }

        let finalCount = (await supervisor.runningSnapshot()).count
        XCTFail("Expected \(expectedCount) running processes, got \(finalCount)")
    }
}
