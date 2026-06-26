import Foundation

/// Turns transcript + notes + slide text into a shareable Traditional-Chinese markdown summary.
/// Supports Anthropic (Claude) and any OpenAI-compatible endpoint (custom base URL + model).
enum SummarizerService {
    static let anthropicEndpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    struct Input {
        var title: String
        var speaker: String
        var transcript: String
        var notes: [(t: TimeInterval, text: String, highlight: Bool)]
        var slideOCR: [(t: TimeInterval, text: String)]
    }

    /// Provider configuration resolved from AppSettings at call time.
    struct Config {
        var provider: LLMProvider
        var anthropicKey: String
        var anthropicModel: String
        var openAIBaseURL: String
        var openAIKey: String
        var openAIModel: String
        var outputLanguage: OutputLanguage
    }

    static func summarize(_ input: Input, config: Config, systemOverride: String? = nil) async throws -> String {
        let trimmed = systemOverride?.trimmingCharacters(in: .whitespacesAndNewlines)
        let system: String
        if let trimmed, !trimmed.isEmpty {
            // Custom prompt: honour it, but steer the output language.
            system = trimmed + "\n\n" + languageDirective(config.outputLanguage)
        } else {
            system = defaultSummaryPrompt(for: config.outputLanguage)
        }
        return try await complete(system: system, user: buildPrompt(input), config: config)
    }

    /// One-line instruction appended to custom prompts so the model writes in the chosen language.
    static func languageDirective(_ lang: OutputLanguage) -> String {
        switch lang {
        case .english: return "Write the entire response in English, including all section headings."
        case .traditionalChinese: return "請全程使用繁體中文輸出，包含所有章節標題。"
        }
    }

    /// Generic chat completion used by both per-session summary and multi-session digest.
    static func complete(system: String, user: String, config: Config) async throws -> String {
        switch config.provider {
        case .anthropic:
            return try await callAnthropic(system: system, user: user,
                                           key: config.anthropicKey, model: config.anthropicModel)
        case .openai:
            return try await callOpenAI(system: system, user: user,
                                        baseURL: config.openAIBaseURL,
                                        key: config.openAIKey, model: config.openAIModel)
        }
    }

    // MARK: - Anthropic

    private static func callAnthropic(system: String, user: String, key: String, model: String) async throws -> String {
        guard !key.isEmpty else { throw SummarizeError.noKey }
        let body: [String: Any] = [
            "model": model.isEmpty ? "claude-sonnet-4-6" : model,
            "max_tokens": 2048,
            "system": system,
            "messages": [["role": "user", "content": user]]
        ]
        var req = URLRequest(url: anthropicEndpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 120

        let (data, response) = try await URLSession.shared.data(for: req)
        try checkHTTP(response, data)
        let decoded = try JSONDecoder().decode(AnthropicResponse.self, from: data)
        let text = decoded.content.compactMap { $0.text }.joined()
        guard !text.isEmpty else { throw SummarizeError.empty }
        return text
    }

    // MARK: - OpenAI-compatible

    private static func callOpenAI(system: String, user: String, baseURL: String, key: String, model: String) async throws -> String {
        let endpoint = try openAIEndpoint(from: baseURL)
        guard !model.trimmingCharacters(in: .whitespaces).isEmpty else { throw SummarizeError.noModel }
        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ],
            "temperature": 0.3,
            "max_tokens": 2048
        ]
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !key.isEmpty { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 120

        let (data, response) = try await URLSession.shared.data(for: req)
        try checkHTTP(response, data)
        let decoded = try JSONDecoder().decode(OpenAIResponse.self, from: data)
        guard let text = decoded.choices.first?.message.content, !text.isEmpty else { throw SummarizeError.empty }
        return text
    }

    /// Normalize a base URL into a full chat-completions endpoint.
    private static func openAIEndpoint(from base: String) throws -> URL {
        var s = base.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { throw SummarizeError.noEndpoint }
        while s.hasSuffix("/") { s.removeLast() }
        if !s.hasSuffix("/chat/completions") { s += "/chat/completions" }
        guard let url = URL(string: s) else { throw SummarizeError.noEndpoint }
        return url
    }

    // MARK: - Shared

    private static func checkHTTP(_ response: URLResponse, _ data: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw SummarizeError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw SummarizeError.api("HTTP \(http.statusCode)：\(msg.prefix(400))")
        }
    }

    /// The built-in default summary prompt for the given output language.
    /// Ships with the app version; shown read-only in Settings.
    static func defaultSummaryPrompt(for lang: OutputLanguage) -> String {
        switch lang {
        case .traditionalChinese: return defaultSummaryPromptZhHant
        case .english: return defaultSummaryPromptEN
        }
    }

    private static let defaultSummaryPromptZhHant = """
    你是一位專業的技術研討會筆記整理助手。使用者剛參加完一場議程，提供了逐字稿、\
    現場筆記與投影片文字。請輸出**繁體中文**、可直接分享給同事的 Markdown 摘要，結構如下：

    ## TL;DR
    （3-5 句話講清楚這場在說什麼、最重要的結論）

    ## 重點整理
    - 條列式，聚焦技術要點、數據、產品名稱與版本

    ## 行動項 / 待追
    - [ ] 用 checkbox 列出值得後續追蹤或評估的事項（若無則寫「無」）

    ## 金句 / 關鍵時刻
    - 「引用」（mm:ss）— 若逐字稿有時間資訊就附上

    要求：忠於原始內容、不要捏造數據；專有名詞保留英文原文；精簡但完整。
    """

    private static let defaultSummaryPromptEN = """
    You are a professional technical-conference note-taking assistant. The user just attended a \
    session and provided the transcript, live notes, and slide text. Produce a shareable Markdown \
    summary in **English** with this structure:

    ## TL;DR
    (3-5 sentences on what the session was about and the most important conclusions)

    ## Key Points
    - Bullet points focused on technical takeaways, numbers, product names and versions

    ## Action Items / Follow-ups
    - [ ] Use checkboxes for things worth following up on or evaluating (write "None" if there are none)

    ## Quotes / Key Moments
    - "Quote" (mm:ss) — include the timestamp when the transcript has timing

    Requirements: stay faithful to the source, do not fabricate data; keep proper nouns in their \
    original form; concise but complete.
    """

    private static func buildPrompt(_ i: Input) -> String {
        var s = "# 議程：\(i.title)\n"
        if !i.speaker.isEmpty { s += "講者：\(i.speaker)\n" }
        s += "\n## 我的現場筆記\n"
        if i.notes.isEmpty { s += "（無）\n" } else {
            for n in i.notes {
                s += "- [\(TimeFmt.clock(n.t))] \(n.highlight ? "⭐ " : "")\(n.text)\n"
            }
        }
        s += "\n## 投影片文字（OCR）\n"
        if i.slideOCR.isEmpty { s += "（無）\n" } else {
            for sl in i.slideOCR {
                s += "### 投影片 @\(TimeFmt.clock(sl.t))\n\(sl.text)\n\n"
            }
        }
        s += "\n## 逐字稿\n"
        s += i.transcript.isEmpty ? "（無逐字稿）" : i.transcript
        return s
    }

    // MARK: - Response models

    private struct AnthropicResponse: Decodable {
        struct Block: Decodable { let type: String; let text: String? }
        let content: [Block]
    }

    private struct OpenAIResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        let choices: [Choice]
    }

    enum SummarizeError: LocalizedError {
        case noKey, noEndpoint, noModel, badResponse, empty, api(String)
        var errorDescription: String? {
            switch self {
            case .noKey: return String(localized: "尚未設定 Anthropic API Key（請到設定填入）。")
            case .noEndpoint: return String(localized: "尚未設定 OpenAI 相容 Endpoint（請到設定填入 Base URL）。")
            case .noModel: return String(localized: "尚未設定 Model 名稱（請到設定填入）。")
            case .badResponse: return String(localized: "API 回應異常。")
            case .empty: return String(localized: "API 回傳空白內容。")
            case .api(let m): return String(localized: "API 錯誤：\(m)")
            }
        }
    }
}
