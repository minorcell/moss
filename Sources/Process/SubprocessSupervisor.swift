import Darwin
import Foundation

// NSFileHandle readability callbacks can arrive from arbitrary threads, so this buffer
// uses an internal lock for synchronization and is explicitly marked @unchecked Sendable.
private final class CapturedOutputBuffer: @unchecked Sendable {
    private struct BufferedStream {
        var data = Data()
        var droppedByteCount = 0
    }

    private let maxBytesPerStream: Int
    private var stdout = BufferedStream()
    private var stderr = BufferedStream()
    private let lock = NSLock()

    init(maxBytesPerStream: Int) {
        self.maxBytesPerStream = max(1, maxBytesPerStream)
    }

    func appendStdout(_ data: Data) {
        lock.lock()
        defer { lock.unlock() }
        append(data, to: &stdout)
    }

    func appendStderr(_ data: Data) {
        lock.lock()
        defer { lock.unlock() }
        append(data, to: &stderr)
    }

    func snapshotStrings() -> (stdout: String, stderr: String) {
        lock.lock()
        defer { lock.unlock() }
        return (
            makeOutputText(from: stdout),
            makeOutputText(from: stderr)
        )
    }

    private func append(_ data: Data, to stream: inout BufferedStream) {
        guard !data.isEmpty else {
            return
        }

        let remaining = max(0, maxBytesPerStream - stream.data.count)
        if remaining > 0 {
            stream.data.append(data.prefix(remaining))
        }

        if data.count > remaining {
            stream.droppedByteCount += data.count - remaining
        }
    }

    private func makeOutputText(from stream: BufferedStream) -> String {
        var text = String(decoding: stream.data, as: UTF8.self)
        if stream.droppedByteCount > 0 {
            text += "\n[truncated \(stream.droppedByteCount) bytes]"
        }
        return text
    }
}

private actor SubprocessCompletion {
    private var result: CommandResult?
    private var waiters: [CheckedContinuation<CommandResult, Never>] = []

    func wait() async -> CommandResult {
        if let result {
            return result
        }

        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func resolve(_ result: CommandResult) {
        self.result = result

        let continuations = waiters
        waiters.removeAll()

        for continuation in continuations {
            continuation.resume(returning: result)
        }
    }
}

actor SubprocessSupervisor {
    private static let maxCapturedOutputBytesPerStream = 1_048_576

    private struct ManagedProcess {
        let handle: SubprocessHandle
        let process: Process
        let scope: SubprocessScope
        let executable: String
        let arguments: [String]
        let startedAt: Date
        let completion: SubprocessCompletion?
        let onTermination: (@Sendable (CommandResult) async -> Void)?
        var processIdentifier: Int32
        var usesProcessGroup: Bool
    }

    private var runningProcesses: [UUID: ManagedProcess] = [:]

    func run(_ request: SubprocessRequest) async throws -> CommandResult {
        try Task.checkCancellation()

        let completion = SubprocessCompletion()
        let handle = try await startInternal(
            request: request,
            completion: completion,
            onTermination: nil
        )

        let result = await withTaskCancellationHandler {
            await completion.wait()
        } onCancel: {
            Task {
                await self.terminate(handle: handle, policy: .immediateKill)
            }
        }

        if Task.isCancelled {
            throw CancellationError()
        }

        return result
    }

    func start(
        _ request: SubprocessRequest,
        onTermination: (@Sendable (CommandResult) async -> Void)? = nil
    ) async throws -> SubprocessHandle {
        try await startInternal(
            request: request,
            completion: nil,
            onTermination: onTermination
        )
    }

    func terminate(
        handle: SubprocessHandle,
        policy: SubprocessTerminationPolicy = .immediateKill
    ) async {
        guard let process = runningProcesses[handle.id] else {
            return
        }

        applyTermination(policy, to: process)
    }

    func terminate(
        scope: SubprocessScope,
        policy: SubprocessTerminationPolicy = .immediateKill
    ) async {
        terminate(
            processes: runningProcesses.values.filter { $0.scope == scope },
            policy: policy
        )
    }

    func terminateAll(
        policy: SubprocessTerminationPolicy = .termThenKill(grace: .milliseconds(250))
    ) async {
        terminate(processes: Array(runningProcesses.values), policy: policy)
    }

    func runningSnapshot() -> [RunningProcessSnapshot] {
        runningProcesses.values
            .map { process in
                RunningProcessSnapshot(
                    handle: process.handle,
                    processIdentifier: process.processIdentifier,
                    scope: process.scope,
                    executable: process.executable,
                    arguments: process.arguments,
                    startedAt: process.startedAt
                )
            }
            .sorted { lhs, rhs in
                lhs.startedAt < rhs.startedAt
            }
    }

    // MARK: - Private

    private func startInternal(
        request: SubprocessRequest,
        completion: SubprocessCompletion?,
        onTermination: (@Sendable (CommandResult) async -> Void)?
    ) async throws -> SubprocessHandle {
        let process = Process()
        process.executableURL = URL(filePath: request.executable)
        process.arguments = request.arguments

        var stdoutPipe: Pipe?
        var stderrPipe: Pipe?
        if request.captureOutput {
            let createdStdout = Pipe()
            let createdStderr = Pipe()
            process.standardOutput = createdStdout
            process.standardError = createdStderr
            stdoutPipe = createdStdout
            stderrPipe = createdStderr
        }

        let handle = SubprocessHandle(id: UUID())
        let startedAt = Date.now
        let capturedStdout = stdoutPipe
        let capturedStderr = stderrPipe
        let outputBuffer = request.captureOutput ? CapturedOutputBuffer(
            maxBytesPerStream: Self.maxCapturedOutputBytesPerStream
        ) : nil

        if let capturedStdout, let outputBuffer {
            capturedStdout.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else { return }
                outputBuffer.appendStdout(data)
            }
        }

        if let capturedStderr, let outputBuffer {
            capturedStderr.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else { return }
                outputBuffer.appendStderr(data)
            }
        }

        process.terminationHandler = { @Sendable [weak self] process in
            capturedStdout?.fileHandleForReading.readabilityHandler = nil
            capturedStderr?.fileHandleForReading.readabilityHandler = nil

            let trailingStdout = capturedStdout?.fileHandleForReading.readDataToEndOfFile() ?? Data()
            let trailingStderr = capturedStderr?.fileHandleForReading.readDataToEndOfFile() ?? Data()

            Task {
                if let outputBuffer {
                    outputBuffer.appendStdout(trailingStdout)
                    outputBuffer.appendStderr(trailingStderr)
                }

                let output = outputBuffer?.snapshotStrings() ?? (stdout: "", stderr: "")
                let result = CommandResult(
                    exitCode: process.terminationStatus,
                    stdout: output.stdout,
                    stderr: output.stderr
                )
                await self?.recordTermination(handleID: handle.id, result: result)
            }
        }

        runningProcesses[handle.id] = ManagedProcess(
            handle: handle,
            process: process,
            scope: request.scope,
            executable: request.executable,
            arguments: request.arguments,
            startedAt: startedAt,
            completion: completion,
            onTermination: onTermination,
            processIdentifier: 0,
            usesProcessGroup: false
        )

        do {
            try process.run()
        } catch {
            runningProcesses.removeValue(forKey: handle.id)
            throw error
        }

        if var running = runningProcesses[handle.id] {
            running.processIdentifier = process.processIdentifier

            if request.createSeparateProcessGroup, running.processIdentifier > 0 {
                let pid = pid_t(running.processIdentifier)
                running.usesProcessGroup = setpgid(pid, pid) == 0
            }

            runningProcesses[handle.id] = running
        }

        return handle
    }

    private func recordTermination(handleID: UUID, result: CommandResult) async {
        guard let managed = runningProcesses.removeValue(forKey: handleID) else {
            return
        }

        if let completion = managed.completion {
            await completion.resolve(result)
        }

        if let onTermination = managed.onTermination {
            Task {
                await onTermination(result)
            }
        }
    }

    private func applyTermination(
        _ policy: SubprocessTerminationPolicy,
        to process: ManagedProcess
    ) {
        switch policy {
        case .immediateKill:
            sendSignal(SIGKILL, to: process)

        case .termThenKill(let grace):
            sendSignal(SIGTERM, to: process)
            let handleID = process.handle.id
            Task {
                try? await Task.sleep(for: grace)
                self.forceKillIfStillRunning(handleID: handleID)
            }
        }
    }

    private func terminate(
        processes: [ManagedProcess],
        policy: SubprocessTerminationPolicy
    ) {
        for process in processes {
            applyTermination(policy, to: process)
        }
    }

    private func forceKillIfStillRunning(handleID: UUID) {
        guard let process = runningProcesses[handleID] else {
            return
        }

        sendSignal(SIGKILL, to: process)
    }

    private func sendSignal(_ signal: Int32, to process: ManagedProcess) {
        let pid = process.processIdentifier

        guard pid > 0 else {
            process.process.terminate()
            return
        }

        let target: pid_t = process.usesProcessGroup ? -pid_t(pid) : pid_t(pid)
        let result = Darwin.kill(target, signal)

        if result != 0, signal == SIGTERM {
            process.process.terminate()
        }
    }
}
