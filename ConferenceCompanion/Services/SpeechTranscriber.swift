import Foundation
import Speech

/// On-device transcription via Apple's Speech framework (SFSpeechRecognizer).
/// Groups recognized segments into readable, time-stamped lines.
final class SpeechTranscriber: TranscriptionProvider {

    func transcribe(fileURL: URL,
                    localeIdentifier: String,
                    progress: @escaping @Sendable (Double) -> Void) async throws -> [TranscriptLine] {
        try await ensureAuthorized()

        let locale = Locale(identifier: localeIdentifier)
        guard let recognizer = SFSpeechRecognizer(locale: locale) else {
            throw TranscriptionError.recognizerUnavailable(localeIdentifier)
        }
        guard recognizer.isAvailable else {
            throw TranscriptionError.recognizerUnavailable(localeIdentifier)
        }

        let request = SFSpeechURLRecognitionRequest(url: fileURL)
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let segments: [SFTranscriptionSegment] = try await withCheckedThrowingContinuation { cont in
            var finished = false
            recognizer.recognitionTask(with: request) { result, error in
                if let error, !finished {
                    finished = true
                    let ns = error as NSError
                    let isDictation = (ns.domain == "kAFAssistantErrorDomain" && ns.code == 1101)
                        || error.localizedDescription.localizedCaseInsensitiveContains("dictation")
                    cont.resume(throwing: isDictation
                        ? TranscriptionError.dictationDisabled
                        : TranscriptionError.failed(error.localizedDescription))
                    return
                }
                guard let result else { return }
                if !result.isFinal {
                    // Best-effort progress from the last segment's end vs. nothing-known total.
                    progress(min(0.95, Double(result.bestTranscription.segments.count) / 400.0))
                    return
                }
                if !finished {
                    finished = true
                    progress(1.0)
                    cont.resume(returning: result.bestTranscription.segments)
                }
            }
        }

        return Self.groupIntoLines(segments)
    }

    // MARK: - Authorization

    private func ensureAuthorized() async throws {
        let status = SFSpeechRecognizer.authorizationStatus()
        switch status {
        case .authorized:
            return
        case .notDetermined:
            let granted = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
                SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0 == .authorized) }
            }
            if !granted { throw TranscriptionError.notAuthorized }
        default:
            throw TranscriptionError.notAuthorized
        }
    }

    // MARK: - Grouping

    /// Combine word-level segments into lines, breaking on long pauses or length.
    private static func groupIntoLines(_ segments: [SFTranscriptionSegment]) -> [TranscriptLine] {
        guard !segments.isEmpty else { return [] }
        var lines: [TranscriptLine] = []
        var words: [String] = []
        var lineStart = segments.first!.timestamp
        var lastEnd = segments.first!.timestamp
        let maxWords = 16
        let pauseGap = 0.9

        for seg in segments {
            let gap = seg.timestamp - lastEnd
            if !words.isEmpty && (gap > pauseGap || words.count >= maxWords) {
                lines.append(TranscriptLine(start: lineStart,
                                            end: lastEnd,
                                            text: words.joined(separator: " ")))
                words.removeAll()
                lineStart = seg.timestamp
            }
            words.append(seg.substring)
            lastEnd = seg.timestamp + seg.duration
        }
        if !words.isEmpty {
            lines.append(TranscriptLine(start: lineStart, end: lastEnd,
                                        text: words.joined(separator: " ")))
        }
        return lines
    }
}
