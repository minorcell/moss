import Foundation

@Observable
@MainActor
final class VoiceSynthesisService {
    var isSpeaking: Bool = false

    private var currentProcess: Process?

    /// rate: 0.1 (slow) … 0.5 (default, ~200 wpm) … 1.0 (fast, ~400 wpm)
    func speak(_ text: String, rate: Float = 0.5) {
        guard text.trimmedNonEmpty != nil else { return }
        stop()

        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/say")
        let wpm = max(100, min(400, Int((rate * 400).rounded())))
        let normalizedText = Self.stripMarkdown(text)
            .replacing("\n\n", with: " [[slnc 300]] ")
            .replacing("\n", with: " ")
        process.arguments = ["-r", "\(wpm)", normalizedText + " [[slnc 400]]"]
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isSpeaking = false
                self?.currentProcess = nil
            }
        }

        do {
            try process.run()
            currentProcess = process
            isSpeaking = true
        } catch {
            isSpeaking = false
        }
    }

    func stop() {
        currentProcess?.terminate()
        currentProcess = nil
        isSpeaking = false
    }

    private static func stripMarkdown(_ text: String) -> String {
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
