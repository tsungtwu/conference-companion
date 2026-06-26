import Foundation
import SwiftUI

/// Supported speech-recognition locales, shared by the new-session sheet, settings and review.
struct SpeechLocale: Identifiable, Hashable {
    let id: String      // BCP-47, e.g. "en-US"
    let name: String
}

enum SpeechLocales {
    static let all: [SpeechLocale] = [
        .init(id: "en-US", name: "English (US)"),
        .init(id: "en-GB", name: "English (UK)"),
        .init(id: "zh-TW", name: "中文（繁體）"),
        .init(id: "zh-CN", name: "中文（简体）"),
        .init(id: "ja-JP", name: "日本語"),
        .init(id: "ko-KR", name: "한국어")
    ]
    static func name(for id: String) -> String {
        all.first { $0.id == id }?.name ?? id
    }
}

/// On-device Whisper model variants (downloaded on first use from argmaxinc/whisperkit-coreml).
struct WhisperModel: Identifiable, Hashable {
    let id: String      // WhisperKit variant name
    let name: String
}

enum WhisperModels {
    static let all: [WhisperModel] = [
        .init(id: "tiny", name: "Tiny（最快、~75MB）"),
        .init(id: "base", name: "Base（推薦平衡、~145MB）"),
        .init(id: "small", name: "Small（較準、~480MB）"),
        .init(id: "large-v3", name: "Large v3（最準、~1.5GB）")
    ]
    static func name(for id: String) -> String { all.first { $0.id == id }?.name ?? id }
}

enum TranscriptionMode: String, CaseIterable, Identifiable {
    case onDevice
    case cloud
    var id: String { rawValue }
    var label: String {
        switch self {
        case .onDevice: return "本機（離線、隱私佳）"
        case .cloud: return "雲端 API（需網路、較準）"
        }
    }
}

enum TranscriptionTiming: String, CaseIterable, Identifiable {
    case afterStop
    case live
    var id: String { rawValue }
    var label: String {
        switch self {
        case .afterStop: return "結束後批次轉（最省電、最穩）"
        case .live: return "即時上字（耗電，需較好裝置）"
        }
    }
}

/// LLM provider for AI summaries.
enum LLMProvider: String, CaseIterable, Identifiable {
    case anthropic
    case openai
    var id: String { rawValue }
    var label: String {
        switch self {
        case .anthropic: return "Anthropic (Claude)"
        case .openai: return "OpenAI 相容（自訂 Endpoint）"
        }
    }
}

/// A user-created, editable summary prompt template. The built-in default is not stored here.
struct PromptTemplate: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var content: String
}

/// User-facing settings, persisted in UserDefaults. API key kept here for MVP simplicity.
@Observable
final class AppSettings {
    static let defaultPromptID = "default"
    var transcriptionMode: TranscriptionMode {
        didSet { defaults.set(transcriptionMode.rawValue, forKey: "transcriptionMode") }
    }
    var transcriptionTiming: TranscriptionTiming {
        didSet { defaults.set(transcriptionTiming.rawValue, forKey: "transcriptionTiming") }
    }
    /// BCP-47 locale for speech recognition, e.g. "en-US", "zh-TW".
    var recognitionLocale: String {
        didSet { defaults.set(recognitionLocale, forKey: "recognitionLocale") }
    }
    // MARK: AI summary provider

    var summaryProvider: LLMProvider {
        didSet { defaults.set(summaryProvider.rawValue, forKey: "summaryProvider") }
    }
    var anthropicAPIKey: String {
        didSet { defaults.set(anthropicAPIKey, forKey: "anthropicAPIKey") }
    }
    var anthropicModel: String {
        didSet { defaults.set(anthropicModel, forKey: "anthropicModel") }
    }
    /// Base URL for an OpenAI-compatible endpoint, e.g. "https://api.openai.com/v1" or a custom gateway.
    var openAIBaseURL: String {
        didSet { defaults.set(openAIBaseURL, forKey: "openAIBaseURL") }
    }
    var openAIAPIKey: String {
        didSet { defaults.set(openAIAPIKey, forKey: "openAIAPIKey") }
    }
    var openAIModel: String {
        didSet { defaults.set(openAIModel, forKey: "openAIModel") }
    }

    /// Selected summary prompt: "default" (built-in) or a custom template id.
    var selectedPromptID: String {
        didSet { defaults.set(selectedPromptID, forKey: "selectedPromptID") }
    }
    /// User-created editable prompt templates.
    var customPrompts: [PromptTemplate] {
        didSet {
            if let data = try? JSONEncoder().encode(customPrompts) {
                defaults.set(data, forKey: "customPrompts")
            }
        }
    }

    /// WhisperKit model variant used for on-device transcription.
    var whisperModel: String {
        didSet { defaults.set(whisperModel, forKey: "whisperModel") }
    }
    /// CoreAudio device UID for recording input; "" = system default.
    var audioInputUID: String {
        didSet { defaults.set(audioInputUID, forKey: "audioInputUID") }
    }
    /// Last event name, prefilled into new sessions for grouping.
    var lastEventName: String {
        didSet { defaults.set(lastEventName, forKey: "lastEventName") }
    }

    private let defaults = UserDefaults.standard

    init() {
        let d = UserDefaults.standard
        self.transcriptionMode = TranscriptionMode(rawValue: d.string(forKey: "transcriptionMode") ?? "") ?? .onDevice
        self.transcriptionTiming = TranscriptionTiming(rawValue: d.string(forKey: "transcriptionTiming") ?? "") ?? .afterStop
        self.recognitionLocale = d.string(forKey: "recognitionLocale") ?? "en-US"
        self.summaryProvider = LLMProvider(rawValue: d.string(forKey: "summaryProvider") ?? "") ?? .anthropic
        self.anthropicAPIKey = d.string(forKey: "anthropicAPIKey") ?? ""
        self.anthropicModel = d.string(forKey: "anthropicModel") ?? "claude-sonnet-4-6"
        self.openAIBaseURL = d.string(forKey: "openAIBaseURL") ?? "https://api.openai.com/v1"
        self.openAIAPIKey = d.string(forKey: "openAIAPIKey") ?? ""
        self.openAIModel = d.string(forKey: "openAIModel") ?? "gpt-4o"
        self.whisperModel = d.string(forKey: "whisperModel") ?? "base"
        self.audioInputUID = d.string(forKey: "audioInputUID") ?? ""
        self.lastEventName = d.string(forKey: "lastEventName") ?? ""
        self.selectedPromptID = d.string(forKey: "selectedPromptID") ?? AppSettings.defaultPromptID
        if let data = d.data(forKey: "customPrompts"),
           let arr = try? JSONDecoder().decode([PromptTemplate].self, from: data) {
            self.customPrompts = arr
        } else {
            self.customPrompts = []
        }
    }

    /// Resolved summary prompt: nil → use the app's built-in default.
    var resolvedSummaryPrompt: String? {
        guard selectedPromptID != AppSettings.defaultPromptID else { return nil }
        return customPrompts.first { $0.id == selectedPromptID }?.content
    }

    @discardableResult
    func addPrompt(name: String, content: String) -> String {
        let template = PromptTemplate(id: UUID().uuidString, name: name, content: content)
        customPrompts.append(template)
        selectedPromptID = template.id
        return template.id
    }

    func deleteSelectedPrompt() {
        guard selectedPromptID != AppSettings.defaultPromptID else { return }
        let id = selectedPromptID
        selectedPromptID = AppSettings.defaultPromptID
        customPrompts.removeAll { $0.id == id }
    }

    /// Why the "generate summary" action might not be ready yet (provider-aware).
    var summaryReadinessWarning: String? {
        switch summaryProvider {
        case .anthropic:
            return anthropicAPIKey.isEmpty ? "需先到設定填入 Anthropic API Key" : nil
        case .openai:
            if openAIBaseURL.trimmingCharacters(in: .whitespaces).isEmpty { return "需先到設定填入 OpenAI 相容 Endpoint" }
            if openAIModel.trimmingCharacters(in: .whitespaces).isEmpty { return "需先到設定填入 Model 名稱" }
            return nil
        }
    }
}
