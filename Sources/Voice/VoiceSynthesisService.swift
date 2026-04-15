import Foundation

@Observable
@MainActor
final class VoiceSynthesisService {
    var isSpeaking: Bool = false

    private let supervisor: SubprocessSupervisor
    private let scope: SubprocessScope
    private var speechQueue: [String] = []
    private var streamingBuffer: String = ""
    private var currentRate: Float = 0.5
    private var generation: UInt64 = 0
    private var isStartingProcess = false

    /// Sentences shorter than this character count are held and merged with the next one.
    private static let minimumSentenceLength = 10

    init(
        supervisor: SubprocessSupervisor = SubprocessSupervisor(),
        scope: SubprocessScope = .voicePlayback
    ) {
        self.supervisor = supervisor
        self.scope = scope
    }

    // MARK: - Public API

    /// Non-streaming: speaks the full text immediately, cancelling anything in progress.
    /// Used for Settings preview.
    func speak(_ text: String, rate: Float = 0.5) {
        guard text.trimmedNonEmpty != nil else { return }
        stop()
        currentRate = rate
        let prepared = Self.prepareForSpeech(text)
        startProcess(text: prepared, drainQueueWhenDone: false)
    }

    /// Streaming: append a LLM delta token and speak any newly completed sentences.
    func appendStreamingText(_ delta: String, rate: Float) {
        guard delta.trimmedNonEmpty != nil else { return }
        currentRate = rate
        streamingBuffer += delta
        drainSentences()
    }

    /// Streaming: flush remaining buffer after the stream ends.
    func flushStreamingText(rate: Float) {
        currentRate = rate
        let remaining = streamingBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        streamingBuffer = ""
        guard !remaining.isEmpty else { return }
        enqueue(remaining)
        playNextIfIdle()
    }

    /// Stop all speech and clear queue/buffer.
    func stop() {
        generation &+= 1
        speechQueue.removeAll()
        streamingBuffer = ""
        isStartingProcess = false
        isSpeaking = false

        Task { [supervisor, scope] in
            await supervisor.terminate(scope: scope, policy: .immediateKill)
        }
    }

    // MARK: - Private queue

    private func drainSentences() {
        while let (sentence, remainder) = Self.extractNextSentence(from: streamingBuffer) {
            streamingBuffer = remainder
            // Hold short sentences: merge them with what's already in the pending slot
            // by prepending back to the buffer so the next boundary picks them up together.
            if sentence.count < Self.minimumSentenceLength {
                streamingBuffer = sentence + streamingBuffer
                break
            }
            enqueue(sentence)
        }
        playNextIfIdle()
    }

    private func enqueue(_ text: String) {
        let prepared = Self.prepareForSpeech(text)
        guard !prepared.isEmpty else { return }
        speechQueue.append(prepared)
    }

    private func playNextIfIdle() {
        guard !isSpeaking, !isStartingProcess, !speechQueue.isEmpty else { return }
        let next = speechQueue.removeFirst()
        startProcess(text: next, drainQueueWhenDone: true)
    }

    private func startProcess(text: String, drainQueueWhenDone: Bool) {
        isStartingProcess = true
        let sequence = generation
        let wpm = max(100, min(400, Int((currentRate * 400).rounded())))

        let request = SubprocessRequest(
            executable: "/usr/bin/say",
            arguments: ["-r", "\(wpm)", text + " [[slnc 80]]"],
            scope: scope,
            captureOutput: false
        )

        Task { [weak self] in
            guard let self else { return }

            do {
                let handle = try await self.supervisor.start(request) { [weak self] _ in
                    await MainActor.run {
                        guard let self else { return }
                        self.finishCurrentPlaybackIfNeeded(
                            sequence: sequence,
                            drainQueueWhenDone: drainQueueWhenDone
                        )
                    }
                }

                let shouldTerminateImmediately = await MainActor.run { () -> Bool in
                    guard self.generation == sequence else {
                        return true
                    }

                    self.isSpeaking = true
                    self.isStartingProcess = false
                    return false
                }

                if shouldTerminateImmediately {
                    await self.supervisor.terminate(handle: handle, policy: .immediateKill)
                }
            } catch {
                await MainActor.run {
                    self.finishCurrentPlaybackIfNeeded(
                        sequence: sequence,
                        drainQueueWhenDone: drainQueueWhenDone
                    )
                }
            }
        }
    }

    private func finishCurrentPlaybackIfNeeded(
        sequence: UInt64,
        drainQueueWhenDone: Bool
    ) {
        guard generation == sequence else { return }

        isSpeaking = false
        isStartingProcess = false
        if drainQueueWhenDone {
            playNextIfIdle()
        }
    }

    // MARK: - Sentence extraction

    /// Extracts the first complete sentence from `text`.
    /// Returns `(sentence, remainder)` or `nil` if no boundary found yet.
    nonisolated static func extractNextSentence(from text: String) -> (String, String)? {
        // Boundaries: Chinese end markers, or English [.!?] before whitespace/end, or newline
        guard let match = text.firstMatch(of: /[。！？\n]|[.!?](?=\s|$)/) else { return nil }
        let sentence = String(text[..<match.range.upperBound])
        let afterBoundary = text[match.range.upperBound...]
        // Strip leading horizontal whitespace from remainder (keep newlines for next split)
        let remainder = String(afterBoundary.drop(while: { $0 == " " || $0 == "\t" }))
        guard sentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
            return nil
        }
        return (sentence, remainder)
    }

    // MARK: - Text preparation

    nonisolated static func prepareForSpeech(_ text: String) -> String {
        normalizeSpeechSymbols(in: stripMarkdown(text))
            .replacing("\n\n", with: " [[slnc 300]] ")
            .replacing("\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Converts punctuation that frequently causes unstable macOS `say` pronunciation
    /// into speech-friendly variants before synthesis.
    nonisolated static func normalizeSpeechSymbols(in text: String) -> String {
        text
            .replacing("《", with: "「")
            .replacing("》", with: "」")
            .replacing("〈", with: "「")
            .replacing("〉", with: "」")
    }

    private nonisolated static func stripMarkdown(_ text: String) -> String {
        var result = text
        // Bold and italic: ***x***, **x**, *x*, ___x___, __x__, _x_
        result = result.replacing(/\*{1,3}([^*]+)\*{1,3}/) { $0.output.1 }
        result = result.replacing(/_{1,3}([^_]+)_{1,3}/) { $0.output.1 }
        // Inline code
        result = result.replacing(/`([^`]*)`/) { $0.output.1 }
        // Headers
        result = result.replacing(/^#{1,6}\s+/.anchorsMatchLineEndings()) { _ in "" }
        // Bullet and numbered list markers
        result = result.replacing(/^\s*[-*+]\s+/.anchorsMatchLineEndings()) { _ in "" }
        result = result.replacing(/^\s*\d+\.\s+/.anchorsMatchLineEndings()) { _ in "" }
        return result
    }
}
