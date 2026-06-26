import Foundation

/// One recognized line with timing relative to the start of the audio.
struct TranscriptLine: Sendable {
    let start: TimeInterval
    let end: TimeInterval
    let text: String
}

/// Abstraction so on-device (Speech / Whisper) and cloud providers are interchangeable.
protocol TranscriptionProvider {
    /// Transcribe a recorded audio file into timed lines.
    /// - Parameter progress: 0...1 progress callback (best effort).
    func transcribe(fileURL: URL,
                    localeIdentifier: String,
                    progress: @escaping @Sendable (Double) -> Void) async throws -> [TranscriptLine]
}

enum TranscriptionError: LocalizedError {
    case notAuthorized
    case dictationDisabled
    case recognizerUnavailable(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notAuthorized: return String(localized: "語音辨識未授權，請到系統設定開啟。")
        case .dictationDisabled:
            return String(localized: "本機逐字稿需先開啟 macOS「聽寫」：系統設定 ▸ 鍵盤 ▸ 聽寫，並下載該語言模型後再試。")
        case .recognizerUnavailable(let l): return String(localized: "此語言（\(l)）的語音辨識目前無法使用。")
        case .failed(let m): return String(localized: "轉逐字稿失敗：\(m)")
        }
    }
}
