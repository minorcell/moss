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
        let normalizedText = text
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
}
