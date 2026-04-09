import Foundation

enum SubprocessScope: Hashable, Sendable {
    case voicePlayback
    case settingsPreviewVoice
    case tooling
    case appLifecycle
}

struct SubprocessRequest: Sendable {
    var executable: String
    var arguments: [String]
    var scope: SubprocessScope
    var captureOutput: Bool = true
    var createSeparateProcessGroup: Bool = true
}

struct SubprocessHandle: Hashable, Sendable {
    let id: UUID
}

enum SubprocessTerminationPolicy: Sendable {
    case termThenKill(grace: Duration)
    case immediateKill
}

struct RunningProcessSnapshot: Sendable {
    let handle: SubprocessHandle
    let processIdentifier: Int32
    let scope: SubprocessScope
    let executable: String
    let arguments: [String]
    let startedAt: Date
}
