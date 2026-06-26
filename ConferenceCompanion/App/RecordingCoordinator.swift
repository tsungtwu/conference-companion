import Foundation
import SwiftData
import AppKit
import PDFKit
import AVFoundation
import Observation

/// Central controller for an in-progress recording session.
/// Owns the AudioRecorder and writes notes / slides / markers anchored to the audio clock.
@MainActor
@Observable
final class RecordingCoordinator {
    let recorder = AudioRecorder()
    let settings: AppSettings

    private(set) var activeSession: Session?
    private(set) var lastFinishedSession: Session?
    var isTranscribing = false
    var transcriptionProgress: Double = 0
    var transcriptionStage = ""
    var lastError: String?
    /// True when the last error was "Siri & Dictation disabled" — UI offers an Open-Settings shortcut.
    var lastErrorIsDictation = false
    /// Non-error informational message (e.g. crash recovery result).
    var notice: String?

    private var modelContext: ModelContext?
    private var autosaveTimer: Timer?

    init(settings: AppSettings) { self.settings = settings }

    func attach(context: ModelContext) { self.modelContext = context }

    var isRecording: Bool { recorder.isRecording }

    // MARK: - Session lifecycle

    func startNewSession(title: String, speaker: String, room: String, track: String,
                         locale: String = "en-US", event: String = "", labels: [String] = []) async {
        guard let modelContext else { return }
        guard await recorder.requestMicAccess() else {
            lastError = String(localized: "未取得麥克風權限，請到「系統設定 ▸ 隱私權與安全性 ▸ 麥克風」開啟。")
            return
        }
        let session = Session(title: title.isEmpty ? String(localized: "未命名議程") : title,
                              speaker: speaker, room: room, track: track,
                              recognitionLocale: locale.isEmpty ? "en-US" : locale)
        session.eventName = event
        session.labels = labels
        modelContext.insert(session)
        let fileName = "audio.m4a"
        let url = Storage.audioURL(sessionID: session.id, fileName: fileName)
        do {
            let uid = settings.audioInputUID.isEmpty ? nil : settings.audioInputUID
            try recorder.start(fileURL: url, inputUID: uid)
            session.audioFileName = fileName
            session.isComplete = false
            activeSession = session
            settings.lastEventName = event
            try? modelContext.save()
            startAutosave()
        } catch {
            lastError = error.localizedDescription
            modelContext.delete(session)
        }
    }

    private func startAutosave() {
        autosaveTimer?.invalidate()
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let s = self.activeSession else { return }
                s.duration = self.recorder.elapsed
                try? self.modelContext?.save()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        autosaveTimer = timer
    }

    private func stopAutosave() {
        autosaveTimer?.invalidate()
        autosaveTimer = nil
    }

    /// On launch, finalize any session that was recording when the app last quit/crashed.
    func recoverInterrupted() async {
        guard let modelContext else { return }
        let descriptor = FetchDescriptor<Session>(predicate: #Predicate { $0.isComplete == false })
        guard let interrupted = try? modelContext.fetch(descriptor), !interrupted.isEmpty else { return }
        var recovered = 0
        for s in interrupted where activeSession?.id != s.id {
            if let name = s.audioFileName {
                let url = Storage.audioURL(sessionID: s.id, fileName: name)
                if FileManager.default.fileExists(atPath: url.path) {
                    let dur = (try? await AVURLAsset(url: url).load(.duration))?.seconds ?? s.duration
                    if dur.isFinite, dur > 0 { s.duration = dur }
                }
            }
            s.isComplete = true
            recovered += 1
        }
        try? modelContext.save()
        if recovered > 0 {
            notice = String(localized: "已復原 \(recovered) 場上次未正常結束的錄音（音訊已保留，可直接轉逐字稿）。")
        }
    }

    func togglePause() {
        recorder.isPaused ? recorder.resume() : recorder.pause()
    }

    /// Delete a session and its media folder. Refuses to delete an in-progress recording.
    func deleteSession(_ session: Session) {
        guard let modelContext, activeSession?.id != session.id else { return }
        try? FileManager.default.removeItem(at: Storage.sessionDir(session.id))
        if lastFinishedSession?.id == session.id { lastFinishedSession = nil }
        modelContext.delete(session)
        try? modelContext.save()
    }

    /// Stops recording, persists duration, then optionally transcribes.
    func stopRecording() async {
        guard let session = activeSession else { return }
        stopAutosave()
        let duration = recorder.stop()
        session.duration = duration
        session.isComplete = true
        try? modelContext?.save()
        let finished = session
        lastFinishedSession = finished
        activeSession = nil

        if settings.transcriptionTiming == .afterStop || settings.transcriptionTiming == .live {
            await transcribe(finished)
        }
    }

    // MARK: - Capture actions (anchored to recorder.elapsed)

    func addNote(_ text: String, highlight: Bool = false) {
        guard let session = activeSession, !text.isEmpty else { return }
        let note = Note(timestamp: recorder.elapsed, text: text, isHighlight: highlight)
        note.session = session
        modelContext?.insert(note)
        try? modelContext?.save()
    }

    func addMarker(label: String = String(localized: "重點")) {
        guard let session = activeSession else { return }
        let marker = Marker(timestamp: recorder.elapsed, label: label)
        marker.session = session
        modelContext?.insert(marker)
        try? modelContext?.save()
    }

    /// Live capture from the camera: persist the current slide at the recording clock.
    func saveSlide(image: NSImage) async {
        guard let session = activeSession else { return }
        await addSlide(to: session, image: image, at: recorder.elapsed)
    }

    /// Live capture from the screen (online meetings) — same flow, source is a screenshot.
    /// `afterDelay` lets the user switch to the meeting window before the shot is taken.
    func captureScreen(afterDelay seconds: Double = 0) async {
        guard activeSession != nil else { return }
        if seconds > 0 {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        }
        guard let session = activeSession else { return }
        let stamp = recorder.elapsed
        do {
            let image = try await ScreenCaptureService.captureMainDisplay()
            await addSlide(to: session, image: image, at: stamp, lossless: true)
        } catch {
            if let e = error as? ScreenCaptureService.CaptureError {
                lastError = e.errorDescription
            } else {
                lastError = String(localized: "截圖失敗：\(error.localizedDescription)。第一次請到「系統設定 ▸ 隱私權與安全性 ▸ 螢幕錄製」開啟並重啟 App。")
            }
        }
    }

    /// Persist one slide image to a session at a given timestamp + run OCR in the background.
    /// Works for any session (used both live and when adding slides later in Review).
    func addSlide(to session: Session, image: NSImage, at time: TimeInterval, lossless: Bool = true) async {
        let ext = lossless ? "png" : "jpg"
        let fileName = "slide_\(Int(time))_\(UUID().uuidString.prefix(6)).\(ext)"
        let url = Storage.slideURL(sessionID: session.id, fileName: fileName)
        guard let data = lossless ? Self.pngData(image) : Self.jpegData(image) else { return }
        try? data.write(to: url)

        let slide = SlideCapture(timestamp: time, imageFileName: fileName)
        slide.session = session
        modelContext?.insert(slide)
        try? modelContext?.save()

        let ocr = await OCRService.recognizeText(in: image)
        slide.ocrText = ocr
        try? modelContext?.save()
    }

    /// Add multiple images later; tiny epsilon offsets keep insertion order in the filmstrip.
    func addImagesLater(to session: Session, images: [NSImage], at baseTime: TimeInterval) async {
        for (i, img) in images.enumerated() {
            await addSlide(to: session, image: img, at: baseTime + Double(i) * 0.001)
        }
    }

    /// Render a PDF page range to images and add them as slides.
    func importPDF(_ url: URL, pageRange: ClosedRange<Int>, to session: Session, at baseTime: TimeInterval) async {
        guard let doc = PDFDocument(url: url) else { lastError = String(localized: "無法開啟 PDF。"); return }
        let lower = max(1, pageRange.lowerBound)
        let upper = min(doc.pageCount, pageRange.upperBound)
        guard lower <= upper else { return }
        var idx = 0
        for p in (lower - 1)...(upper - 1) {
            guard let page = doc.page(at: p) else { continue }
            await addSlide(to: session, image: Self.pdfPageImage(page), at: baseTime + Double(idx) * 0.001)
            idx += 1
        }
    }

    static func pdfPageImage(_ page: PDFPage, targetWidth: CGFloat = 1600) -> NSImage {
        let bounds = page.bounds(for: .mediaBox)
        let scale = bounds.width > 0 ? targetWidth / bounds.width : 1
        let size = NSSize(width: bounds.width * scale, height: bounds.height * scale)
        return page.thumbnail(of: size, for: .mediaBox)
    }

    // MARK: - Transcription

    func transcribe(_ session: Session) async {
        guard let fileName = session.audioFileName else { return }
        let url = Storage.audioURL(sessionID: session.id, fileName: fileName)
        guard FileManager.default.fileExists(atPath: url.path) else { return }

        isTranscribing = true
        transcriptionProgress = 0
        transcriptionStage = String(localized: "準備中…")
        lastErrorIsDictation = false
        session.transcriptionStatus = "running"
        try? modelContext?.save()

        // On-device = WhisperKit (offline). Cloud is Phase 2 → gracefully fall back.
        if settings.transcriptionMode == .cloud {
            lastError = String(localized: "雲端逐字稿為 Phase 2，本次改用本機（Whisper）辨識。")
        }
        let provider: TranscriptionProvider = WhisperTranscriber(
            model: settings.whisperModel,
            onModelLoading: { [weak self] in
                Task { @MainActor in self?.transcriptionStage = String(localized: "下載／載入模型中…（首次較久，需網路）") }
            })

        do {
            let lines = try await provider.transcribe(
                fileURL: url,
                localeIdentifier: session.recognitionLocale,
                progress: { [weak self] p in
                    Task { @MainActor in
                        self?.transcriptionProgress = p
                        if p > 0 { self?.transcriptionStage = String(localized: "辨識中…") }
                    }
                })
            // Replace any prior segments.
            for old in session.segments { modelContext?.delete(old) }
            for line in lines {
                let seg = TranscriptSegment(start: line.start, end: line.end,
                                            text: line.text, source: "ondevice")
                seg.session = session
                modelContext?.insert(seg)
            }
            session.transcriptionStatus = "done"
        } catch {
            session.transcriptionStatus = "failed"
            lastError = error.localizedDescription
            if case TranscriptionError.dictationDisabled = error { lastErrorIsDictation = true }
        }
        try? modelContext?.save()
        isTranscribing = false
        transcriptionStage = ""
    }

    // MARK: - Summary

    func generateSummary(for session: Session) async {
        let transcript = session.segments
            .sorted { $0.start < $1.start }
            .map { "[\(TimeFmt.clock($0.start))] \($0.text)" }
            .joined(separator: "\n")
        let input = SummarizerService.Input(
            title: session.title,
            speaker: session.speaker,
            transcript: transcript,
            notes: session.notes.sorted { $0.timestamp < $1.timestamp }
                .map { ($0.timestamp, $0.text, $0.isHighlight) },
            slideOCR: session.slides.sorted { $0.timestamp < $1.timestamp }
                .filter { !$0.ocrText.isEmpty }
                .map { ($0.timestamp, $0.ocrText) })
        do {
            let text = try await SummarizerService.summarize(
                input, config: makeSummaryConfig(), systemOverride: settings.resolvedSummaryPrompt)
            session.summaryText = text
            try? modelContext?.save()
            // YouTube-style chapters, generated automatically after the summary.
            await generateChapters(for: session)
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Split the talk into timestamped sections (like YouTube chapters) from the transcript.
    func generateChapters(for session: Session) async {
        let segs = session.segments.sorted { $0.start < $1.start }
        guard !segs.isEmpty else { return }
        let transcript = segs.map { "[\(TimeFmt.clock($0.start))] \($0.text)" }.joined(separator: "\n")
        let system: String
        switch settings.summaryOutputLanguage {
        case .traditionalChinese:
            system = """
            你是影片章節編輯。根據帶時間戳的逐字稿，把內容切成數個章節（像 YouTube chapters）。
            規則：每章一行，格式「mm:ss 章節標題」；時間用逐字稿裡出現過的時間戳，第一章必須是 00:00；
            標題精簡（≤14 字）、繁體中文、專有名詞保留英文；依長度抓 3-8 章。只輸出章節行，不要其他文字。
            """
        case .english:
            system = """
            You are a video chapter editor. From the timestamped transcript, split the content into \
            several chapters (like YouTube chapters).
            Rules: one chapter per line, formatted "mm:ss Chapter Title"; use timestamps that appear in \
            the transcript, the first chapter must be 00:00; keep titles short (≤6 words) in English, \
            keep proper nouns as-is; produce 3-8 chapters by length. Output only the chapter lines, nothing else.
            """
        }
        let user = "議程：\(session.title)\n\n逐字稿：\n\(transcript)"
        do {
            let out = try await SummarizerService.complete(system: system, user: user, config: makeSummaryConfig())
            let parsed = Self.parseChapters(out)
            guard !parsed.isEmpty else { return }
            for old in session.chapters { modelContext?.delete(old) }
            for c in parsed {
                let ch = Chapter(timestamp: c.t, title: c.title)
                ch.session = session
                modelContext?.insert(ch)
            }
            try? modelContext?.save()
        } catch {
            lastError = error.localizedDescription
        }
    }

    static func parseChapters(_ s: String) -> [(t: TimeInterval, title: String)] {
        var result: [(TimeInterval, String)] = []
        for raw in s.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "^[-•*]\\s*", with: "", options: .regularExpression)
            guard let r = line.range(of: "^(\\d{1,2}:\\d{2}(?::\\d{2})?)", options: .regularExpression) else { continue }
            let tsStr = String(line[r])
            let title = line[r.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " \t-—|｜:："))
            guard !title.isEmpty else { continue }
            result.append((parseClock(tsStr), title))
        }
        return result.sorted { $0.0 < $1.0 }
    }

    private static func parseClock(_ s: String) -> Double {
        let p = s.split(separator: ":").compactMap { Double($0) }
        if p.count == 3 { return p[0] * 3600 + p[1] * 60 + p[2] }
        if p.count == 2 { return p[0] * 60 + p[1] }
        return 0
    }

    private func makeSummaryConfig() -> SummarizerService.Config {
        SummarizerService.Config(
            provider: settings.summaryProvider,
            anthropicKey: settings.anthropicAPIKey,
            anthropicModel: settings.anthropicModel,
            openAIBaseURL: settings.openAIBaseURL,
            openAIKey: settings.openAIAPIKey,
            openAIModel: settings.openAIModel,
            outputLanguage: settings.summaryOutputLanguage)
    }

    /// Merge several sessions into one event/day digest (markdown).
    func generateDigest(of sessions: [Session]) async -> String? {
        guard !sessions.isEmpty else { return nil }
        var user = "以下是我在這個活動參加的多場議程內容，請彙整成一份「活動總覽」。\n\n"
        for s in sessions.sorted(by: { $0.startedAt < $1.startedAt }) {
            user += "## \(s.title)" + (s.speaker.isEmpty ? "" : "（\(s.speaker)）") + "\n"
            if let sum = s.summaryText, !sum.isEmpty {
                user += sum + "\n\n"
            } else {
                let notes = s.notes.sorted { $0.timestamp < $1.timestamp }.map { "- \($0.text)" }.joined(separator: "\n")
                user += (notes.isEmpty ? "（這場尚無摘要或筆記）" : notes) + "\n\n"
            }
        }
        let system: String
        switch settings.summaryOutputLanguage {
        case .traditionalChinese:
            system = """
            你是研討會總整理助手。把使用者參加的多場議程彙整成**繁體中文** Markdown，結構：
            ## 活動總覽（2-3 句）
            ## 跨場主題與趨勢
            ## 各場精華（每場 1-2 句）
            ## 我的行動清單
            - [ ] …
            忠於內容、精簡、專有名詞保留英文。
            """
        case .english:
            system = """
            You are a conference recap assistant. Combine the user's multiple sessions into an \
            **English** Markdown overview with this structure:
            ## Event Overview (2-3 sentences)
            ## Cross-session Themes & Trends
            ## Session Highlights (1-2 sentences each)
            ## My Action List
            - [ ] …
            Stay faithful to the content, be concise, keep proper nouns as-is.
            """
        }
        do {
            return try await SummarizerService.complete(system: system, user: user, config: makeSummaryConfig())
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    // MARK: - Helpers

    static func jpegData(_ image: NSImage, quality: CGFloat = 0.92) -> Data? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: quality])
    }

    /// Lossless PNG — keeps screenshot text crisp.
    static func pngData(_ image: NSImage) -> Data? {
        if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
        }
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
