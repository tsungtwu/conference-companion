import SwiftUI

struct SettingsView: View {
    @Environment(AppSettings.self) private var settingsEnv
    /// UI language when this Settings window opened — used to detect a pending relaunch.
    @State private var initialAppLanguage: AppLanguage?

    var body: some View {
        @Bindable var settings = settingsEnv
        Form {
            Section("語言") {
                Picker("App 介面語言", selection: $settings.appLanguage) {
                    ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
                }
                Picker("摘要輸出語言", selection: $settings.summaryLanguage) {
                    ForEach(SummaryLanguage.allCases) { Text($0.label).tag($0) }
                }
                if let initial = initialAppLanguage, settings.appLanguage != initial {
                    HStack(spacing: Space.m) {
                        Text("介面語言變更需重新啟動 App 才會套用。")
                            .font(.system(size: 11)).foregroundStyle(Theme.text3)
                        Spacer()
                        Button("立即重新啟動") { AppRelauncher.relaunch() }
                    }
                }
                Text("「摘要輸出語言」即時生效，下次產生摘要就套用；可與介面語言分開設定。")
                    .font(.system(size: 11)).foregroundStyle(Theme.text3)
            }

            Section("逐字稿") {
                Picker("辨識來源", selection: $settings.transcriptionMode) {
                    ForEach(TranscriptionMode.allCases) { Text($0.label).tag($0) }
                }
                Picker("產生時機", selection: $settings.transcriptionTiming) {
                    ForEach(TranscriptionTiming.allCases) { Text($0.label).tag($0) }
                }
                Picker("預設講者語言", selection: $settings.recognitionLocale) {
                    ForEach(SpeechLocales.all) { Text($0.name).tag($0.id) }
                }
                Picker("本機模型（Whisper）", selection: $settings.whisperModel) {
                    ForEach(WhisperModels.all) { Text($0.name).tag($0.id) }
                }
                Text("講者語言為「新錄製」的預設值；每場可在開始錄製時或回顧頁單獨調整。")
                    .font(.system(size: 11)).foregroundStyle(Theme.text3)
                Text("本機逐字稿改用 WhisperKit（離線、不需開啟系統聽寫）；所選模型首次使用會自動下載一次。雲端逐字稿為 Phase 2，目前自動改用本機。")
                    .font(.system(size: 11)).foregroundStyle(Theme.text3)
            }

            Section("AI 總結") {
                Picker("Provider", selection: $settings.summaryProvider) {
                    ForEach(LLMProvider.allCases) { Text($0.label).tag($0) }
                }
                switch settings.summaryProvider {
                case .anthropic:
                    SecureField("Anthropic API Key", text: $settings.anthropicAPIKey)
                    TextField("Model", text: $settings.anthropicModel)
                        .font(.system(size: 12, design: .monospaced))
                    Text("例：claude-sonnet-4-6、claude-opus-4-8")
                        .font(.system(size: 11)).foregroundStyle(Theme.text3)
                case .openai:
                    TextField("Base URL", text: $settings.openAIBaseURL)
                        .font(.system(size: 12, design: .monospaced))
                    SecureField("API Key（本機服務可留空）", text: $settings.openAIAPIKey)
                    TextField("Model", text: $settings.openAIModel)
                        .font(.system(size: 12, design: .monospaced))
                    Text("會呼叫 {Base URL}/chat/completions。例：OpenAI https://api.openai.com/v1（gpt-4o）、OpenRouter、Azure、本機 Ollama/LM Studio、公司 gateway。")
                        .font(.system(size: 11)).foregroundStyle(Theme.text3)
                }
                Text("API Key 存在本機 UserDefaults，不外傳第三方。")
                    .font(.system(size: 11)).foregroundStyle(Theme.text3)
            }

            Section("摘要 Prompt 範本") {
                Picker("使用範本", selection: $settings.selectedPromptID) {
                    Text("預設（內建，隨版本更新）").tag(AppSettings.defaultPromptID)
                    ForEach(settings.customPrompts) { Text($0.name).tag($0.id) }
                }

                if settings.selectedPromptID == AppSettings.defaultPromptID {
                    ScrollView {
                        Text(SummarizerService.defaultSummaryPrompt(for: settings.summaryOutputLanguage))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.text3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: 120)
                    Button("以預設為基礎，新建可編輯範本") {
                        settings.addPrompt(name: String(localized: "我的範本"),
                                           content: SummarizerService.defaultSummaryPrompt(for: settings.summaryOutputLanguage))
                    }
                    Text("預設範本不可編輯、會隨 App 版本更新；要客製就新建一個。")
                        .font(.system(size: 11)).foregroundStyle(Theme.text3)
                } else if let template = selectedTemplateBinding() {
                    TextField("範本名稱", text: template.name)
                    TextEditor(text: template.content)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(height: 180)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(Theme.surface1, in: RoundedRectangle(cornerRadius: Radius.control))
                        .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(Theme.border, lineWidth: 1))
                    HStack {
                        Button("再新建一個") {
                            settings.addPrompt(name: String(localized: "我的範本"),
                                               content: SummarizerService.defaultSummaryPrompt(for: settings.summaryOutputLanguage))
                        }
                        Spacer()
                        Button("刪除此範本", role: .destructive) { settings.deleteSelectedPrompt() }
                            .foregroundStyle(Theme.rec)
                    }
                    Text("此範本是 AI 摘要的 system prompt；變更即時生效、不需重發版。")
                        .font(.system(size: 11)).foregroundStyle(Theme.text3)
                }
            }

            Section("儲存位置") {
                HStack {
                    Text(Storage.root.path)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.text3)
                        .lineLimit(2).truncationMode(.middle)
                    Spacer()
                    Button("開啟") { NSWorkspace.shared.open(Storage.root) }
                }
            }
        }
        .formStyle(.grouped)
        .padding(Space.l)
        .background(Theme.base)
        .onAppear { if initialAppLanguage == nil { initialAppLanguage = settingsEnv.appLanguage } }
    }

    /// Binding into the currently selected custom template (mutations persist via AppSettings).
    private func selectedTemplateBinding() -> Binding<PromptTemplate>? {
        guard settingsEnv.customPrompts.contains(where: { $0.id == settingsEnv.selectedPromptID }) else { return nil }
        return Binding(
            get: {
                settingsEnv.customPrompts.first { $0.id == settingsEnv.selectedPromptID }
                    ?? PromptTemplate(id: "", name: "", content: "")
            },
            set: { newValue in
                if let i = settingsEnv.customPrompts.firstIndex(where: { $0.id == newValue.id }) {
                    settingsEnv.customPrompts[i] = newValue
                }
            })
    }
}
