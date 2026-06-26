import Foundation
import WhisperKit

/// On-device transcription via WhisperKit (Core ML Whisper). Fully offline after the
/// model is downloaded once; no macOS Dictation dependency, handles long files via VAD chunking.
final class WhisperTranscriber: TranscriptionProvider {
    let model: String
    /// Called when the (potentially slow, network) model load begins, so the UI can show a stage.
    let onModelLoading: (@Sendable () -> Void)?

    init(model: String, onModelLoading: (@Sendable () -> Void)? = nil) {
        self.model = model
        self.onModelLoading = onModelLoading
    }

    func transcribe(fileURL: URL,
                    localeIdentifier: String,
                    progress: @escaping @Sendable (Double) -> Void) async throws -> [TranscriptLine] {
        onModelLoading?()
        let pipe: WhisperKit
        do {
            pipe = try await WhisperPipelineCache.shared.pipeline(model: model)
        } catch {
            throw TranscriptionError.failed(String(localized: "模型載入失敗（首次需下載，請確認網路）：\(error.localizedDescription)"))
        }

        var options = DecodingOptions()
        options.task = .transcribe
        options.language = Self.whisperLanguage(from: localeIdentifier)
        options.withoutTimestamps = false      // keep segment-level start/end
        options.wordTimestamps = true          // word-level timing → split into time-stamped lines
        // NOTE: do NOT set skipSpecialTokens — in 0.18 it can blank out per-segment text.
        // We strip <|...|> tokens ourselves in clean().

        let counter = ProgressCounter()
        let results: [TranscriptionResult]
        do {
            results = try await pipe.transcribe(audioPath: fileURL.path, decodeOptions: options) { _ in
                counter.n += 1
                progress(min(0.95, 1 - exp(-0.05 * Double(counter.n))))
                return true
            }
        } catch {
            throw TranscriptionError.failed(error.localizedDescription)
        }
        progress(1.0)

        let segments = results.flatMap { $0.segments }
        let words = segments.flatMap { $0.words ?? [] }

        var lines: [TranscriptLine]
        if !words.isEmpty {
            // Preferred: regroup word-level timings into readable, time-stamped lines.
            lines = Self.groupWords(words)
        } else {
            // No word timings → fall back to coarse segment lines.
            lines = segments
                .map { TranscriptLine(start: TimeInterval($0.start),
                                      end: TimeInterval($0.end),
                                      text: Self.clean($0.text)) }
                .filter { !$0.text.isEmpty }
        }
        // Last resort: one line from the whole result text.
        if lines.isEmpty {
            let whole = Self.clean(results.map { $0.text }.joined(separator: " "))
            if !whole.isEmpty {
                let end = segments.map { TimeInterval($0.end) }.max() ?? 0
                lines = [TranscriptLine(start: 0, end: end, text: whole)]
            }
        }
        return lines
    }

    /// Group word-level timings into lines, breaking on pauses, sentence punctuation, or length.
    private static func groupWords(_ words: [WordTiming]) -> [TranscriptLine] {
        var lines: [TranscriptLine] = []
        var buf: [WordTiming] = []
        let maxWords = 14
        let pauseGap: Float = 0.8

        func flush() {
            guard let first = buf.first, let last = buf.last else { return }
            let text = clean(buf.map { $0.word }.joined())
            if !text.isEmpty {
                lines.append(TranscriptLine(start: TimeInterval(first.start),
                                            end: TimeInterval(last.end),
                                            text: text))
            }
            buf.removeAll()
        }

        for w in words {
            if let last = buf.last, w.start - last.end > pauseGap { flush() }
            buf.append(w)
            let trimmed = w.word.trimmingCharacters(in: .whitespaces)
            let endsSentence = trimmed.last.map { "。．.?!？！".contains($0) } ?? false
            if buf.count >= maxWords || endsSentence { flush() }
        }
        flush()
        return lines
    }

    /// Strip any leftover Whisper special / timestamp tokens like `<|...|>` and tidy whitespace.
    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "<\\|[^>]*?\\|>", with: "", options: .regularExpression)
         .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
         .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Map a BCP-47 locale (e.g. "en-US", "zh-TW") to a Whisper language code ("en", "zh").
    static func whisperLanguage(from localeIdentifier: String) -> String {
        String(localeIdentifier.split(separator: "-").first ?? "en").lowercased()
    }
}

private final class ProgressCounter { var n = 0 }

/// Caches a loaded WhisperKit pipeline so we don't re-download/re-init per transcription.
actor WhisperPipelineCache {
    static let shared = WhisperPipelineCache()
    private var pipe: WhisperKit?
    private var loadedModel: String?

    func pipeline(model: String) async throws -> WhisperKit {
        if let pipe, loadedModel == model { return pipe }
        let config = WhisperKitConfig(model: model, download: true)
        let p = try await WhisperKit(config)
        pipe = p
        loadedModel = model
        return p
    }
}
