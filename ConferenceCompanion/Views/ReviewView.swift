import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers

struct ReviewView: View {
    @Bindable var session: Session
    @Environment(RecordingCoordinator.self) private var coordinator
    @State private var player = AudioPlayerModel()
    @State private var isSummarizing = false
    @State private var isChaptering = false
    @State private var pickedPDF: PickedPDF?
    @State private var showCameraAdd = false
    @State private var previewSlide: SlideCapture?
    @AppStorage("reviewRightWidth") private var rightWidth: Double = 420
    @State private var dragStartWidth: Double?

    private var audioURL: URL? {
        guard let name = session.audioFileName else { return nil }
        let url = Storage.audioURL(sessionID: session.id, fileName: name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if audioURL != nil { playerBar }
            Divider().overlay(Theme.border)
            HStack(alignment: .top, spacing: 0) {
                leftColumn
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, Space.l)
                resizeHandle
                rightColumn
                    .frame(width: CGFloat(rightWidth))
                    .padding(.leading, Space.l)
            }
            .padding(Space.l)
        }
        .background(Theme.base)
        .task(id: session.id) {
            player.unload()
            if let url = audioURL { player.load(url: url) }
        }
        .onDisappear { player.unload() }
        .sheet(item: $pickedPDF) { picked in
            PDFImportView(url: picked.url) { range in
                let t = player.currentTime
                Task { await coordinator.importPDF(picked.url, pageRange: range, to: session, at: t) }
            }
        }
        .sheet(isPresented: $showCameraAdd) {
            CameraCaptureView { image in
                let t = player.currentTime
                Task { await coordinator.addSlide(to: session, image: image, at: t) }
            }
        }
        .sheet(item: $previewSlide) { slide in
            SlidePreviewView(sessionID: session.id, slide: slide) { player.seek(to: $0) }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.m) {
                TextField("議程名稱", text: $session.title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.text1)
                Spacer()
                transcriptStatusPill
                shareMenu
            }
            HStack(spacing: Space.s) {
                if !session.speaker.isEmpty { metaLabel("person", session.speaker) }
                if !session.room.isEmpty { metaLabel("mappin.and.ellipse", session.room) }
                if !session.eventName.isEmpty { metaLabel("calendar.badge.clock", session.eventName) }
                metaLabel("clock", TimeFmt.clock(session.duration))
                metaLabel("calendar", dateString(session.startedAt))
            }
            LabelEditor(labels: $session.labels)
                .frame(maxWidth: 460)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
    }

    private func metaLabel(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 11)).foregroundStyle(Theme.text3)
    }

    private var transcriptStatusPill: some View {
        Group {
            switch session.transcriptionStatus {
            case "running": StatusPill(text: "轉逐字稿中…", color: Theme.info)
            case "done": StatusPill(text: "逐字稿完成", color: Theme.success)
            case "failed": StatusPill(text: "逐字稿失敗", color: Theme.rec)
            default: StatusPill(text: "尚無逐字稿", color: Theme.text3)
            }
        }
    }

    private var shareMenu: some View {
        Menu {
            Button { ExportService.copyToPasteboard(session) } label: {
                Label("複製分享摘要", systemImage: "doc.on.clipboard")
            }
            Button { ExportService.saveMarkdown(session) } label: {
                Label("匯出 Markdown…", systemImage: "square.and.arrow.down")
            }
            Button { ExportService.exportBundle(session) } label: {
                Label("匯出含投影片的 .zip…", systemImage: "doc.zipper")
            }
            Divider()
            Button { Task { await coordinator.transcribe(session) } } label: {
                Label("重新轉逐字稿", systemImage: "arrow.clockwise")
            }
        } label: {
            Label("分享 / 匯出", systemImage: "square.and.arrow.up")
                .font(.system(size: 12, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .tint(Theme.accent)
    }

    // MARK: Player bar

    private var playerBar: some View {
        HStack(spacing: Space.m) {
            Button { player.playPause() } label: {
                Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 30)).foregroundStyle(Theme.accent)
            }.buttonStyle(.plain)

            Text(TimeFmt.clock(player.currentTime))
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.text2)
                .frame(width: 56, alignment: .leading)

            TimelineScrubber(
                current: player.currentTime,
                duration: max(player.duration, session.duration),
                markers: session.markers.map { $0.timestamp },
                slides: session.slides.map { $0.timestamp },
                chapters: session.chapters.map { $0.timestamp },
                onSeek: { player.seek(to: $0) })
            .frame(height: 28)

            Text(TimeFmt.clock(max(player.duration, session.duration)))
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.text3)
                .frame(width: 56, alignment: .trailing)

            Menu("\(String(format: "%.2g", player.rate))×") {
                ForEach([1.0, 1.25, 1.5, 2.0], id: \.self) { r in
                    Button("\(String(format: "%.2g", r))×") { player.rate = Float(r) }
                }
            }
            .menuStyle(.borderlessButton).fixedSize().tint(Theme.text2)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
    }

    // MARK: Draggable splitter between transcript and summary

    private var resizeHandle: some View {
        ZStack {
            Color.clear.frame(width: 12)
            RoundedRectangle(cornerRadius: 2).fill(Theme.borderStrong).frame(width: 4, height: 40)
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
        }
        .gesture(
            DragGesture()
                .onChanged { value in
                    if dragStartWidth == nil { dragStartWidth = rightWidth }
                    let proposed = (dragStartWidth ?? rightWidth) - Double(value.translation.width)
                    rightWidth = min(820, max(300, proposed))
                }
                .onEnded { _ in dragStartWidth = nil }
        )
    }

    // MARK: Left column — transcript + slides

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            if !session.segments.isEmpty { chaptersSection }
            HStack {
                SectionLabel(text: "逐字稿", systemImage: "text.alignleft")
                Spacer()
                if coordinator.isTranscribing {
                    HStack(spacing: Space.xs) {
                        ProgressView().controlSize(.small)
                        Text(coordinator.transcriptionStage.isEmpty
                             ? "\(Int(coordinator.transcriptionProgress * 100))%"
                             : coordinator.transcriptionStage)
                            .font(.system(size: 11)).foregroundStyle(Theme.text3)
                    }
                }
                Menu {
                    ForEach(SpeechLocales.all) { loc in
                        Button(loc.name) { session.recognitionLocale = loc.id }
                    }
                } label: {
                    Label(SpeechLocales.name(for: session.recognitionLocale), systemImage: "globe")
                        .font(.system(size: 11))
                }
                .menuStyle(.borderlessButton).fixedSize().tint(Theme.text2)
                .help(String(localized: "這場的講者語言；改完可重轉逐字稿"))
            }
            transcriptArea
            HStack {
                SectionLabel(text: "投影片", systemImage: "rectangle.on.rectangle")
                Spacer()
                Text("加到 \(TimeFmt.clock(player.currentTime))")
                    .font(.system(size: 11)).foregroundStyle(Theme.text3)
                Menu {
                    Button { importImages() } label: { Label("從圖片檔加入…", systemImage: "photo.on.rectangle.angled") }
                    Button { pickPDF() } label: { Label("從投影片 PDF…（可預覽）", systemImage: "doc.richtext") }
                    Button { showCameraAdd = true } label: { Label("用相機拍…", systemImage: "camera") }
                } label: {
                    Label("加投影片", systemImage: "plus")
                        .font(.system(size: 11, weight: .semibold))
                }
                .menuStyle(.borderlessButton).fixedSize().tint(Theme.accent)
                .help(String(localized: "投影片會錨定到目前的播放位置"))
            }
            slidesFilmstrip
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var chaptersSection: some View {
        let chs = session.chapters.sorted { $0.timestamp < $1.timestamp }
        HStack {
            SectionLabel(text: "章節", systemImage: "list.bullet.indent")
            Spacer()
            if isChaptering {
                ProgressView().controlSize(.small)
            } else {
                Button {
                    Task { isChaptering = true; await coordinator.generateChapters(for: session); isChaptering = false }
                } label: {
                    Label(chs.isEmpty ? "產生章節" : "重新產生", systemImage: "sparkles").font(.system(size: 11))
                }
                .buttonStyle(.plain).foregroundStyle(Theme.accent)
            }
        }
        if !chs.isEmpty {
            VStack(spacing: 2) {
                ForEach(chs) { ch in
                    let active = activeChapterID(chs) == ch.id
                    Button { player.seek(to: ch.timestamp) } label: {
                        HStack(spacing: Space.s) {
                            TimeChip(seconds: ch.timestamp, highlighted: active)
                                .frame(width: 52, alignment: .leading)
                            Text(ch.title)
                                .font(.system(size: 12, weight: active ? .semibold : .regular))
                                .foregroundStyle(active ? Theme.text1 : Theme.text2)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.vertical, 4).padding(.horizontal, Space.s)
                        .background(active ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: Radius.control))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .card(padding: Space.s)
        }
    }

    private func activeChapterID(_ chs: [Chapter]) -> UUID? {
        chs.last { $0.timestamp <= player.currentTime }?.id
    }

    @ViewBuilder private var transcriptArea: some View {
        let segs = session.segments.sorted { $0.start < $1.start }
        if segs.isEmpty {
            let emptyMsg: String = {
                switch session.transcriptionStatus {
                case "failed": return String(localized: "逐字稿產生失敗，可重試。長檔的本機辨識較花時間。")
                case "done": return String(localized: "沒有偵測到語音內容。可能太小聲、麥克風沒選對，或講者語言（右上🌐）與內容不符——調整後可重轉。")
                default: return String(localized: "這場還沒有逐字稿。")
                }
            }()
            VStack(spacing: Space.m) {
                Text(emptyMsg)
                    .font(.system(size: 12)).foregroundStyle(Theme.text3)
                    .multilineTextAlignment(.center)
                CapsuleButton(title: coordinator.isTranscribing ? "轉換中…" : "轉逐字稿",
                              systemImage: "waveform", prominent: true) {
                    Task { await coordinator.transcribe(session) }
                }
                .disabled(coordinator.isTranscribing)
            }
            .frame(maxWidth: .infinity, minHeight: 220)
            .card()
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(segs) { seg in
                            transcriptRow(seg, isCurrent: isCurrent(seg))
                                .id(seg.id)
                                .onTapGesture { player.seek(to: seg.start) }
                        }
                    }
                    .padding(Space.s)
                }
                .frame(maxHeight: .infinity)
                .card(padding: 0)
                .onChange(of: currentSegmentID(segs)) { _, id in
                    if let id { withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) } }
                }
            }
        }
    }

    private func transcriptRow(_ seg: TranscriptSegment, isCurrent: Bool) -> some View {
        HStack(alignment: .top, spacing: Space.s) {
            TimeChip(seconds: seg.start, highlighted: isCurrent)
                .frame(width: 52, alignment: .leading)
            Text(seg.text)
                .font(.system(size: 13))
                .foregroundStyle(isCurrent ? Theme.text1 : Theme.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Space.s).padding(.vertical, Space.xs + 1)
        .background(isCurrent ? Theme.accentSoft : .clear,
                    in: RoundedRectangle(cornerRadius: Radius.control))
        .contentShape(Rectangle())
    }

    @ViewBuilder private var slidesFilmstrip: some View {
        let slides = session.slides.sorted { $0.timestamp < $1.timestamp }
        if slides.isEmpty {
            Text("這場沒有拍投影片。").font(.system(size: 12)).foregroundStyle(Theme.text3)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    ForEach(slides) { slide in
                        VStack(spacing: 4) {
                            SlideThumbnail(sessionID: session.id, fileName: slide.imageFileName)
                                .frame(width: 150, height: 90)
                                .clipShape(RoundedRectangle(cornerRadius: Radius.control))
                                .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(Theme.border, lineWidth: 1))
                            TimeChip(seconds: slide.timestamp)
                        }
                        .onTapGesture { previewSlide = slide }
                    }
                }
            }
            .frame(height: 120)
        }
    }

    // MARK: Right column — AI summary + notes

    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.m) {
                SectionLabel(text: "AI 總結", systemImage: "sparkles")
                Spacer()
                if let text = session.summaryText, !text.isEmpty {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.clipboard").font(.system(size: 11))
                    }.buttonStyle(.plain).foregroundStyle(Theme.text3).help(String(localized: "複製摘要"))
                    Button { Task { await regenerate() } } label: {
                        Image(systemName: "arrow.clockwise").font(.system(size: 11))
                    }.buttonStyle(.plain).foregroundStyle(Theme.text3).help(String(localized: "重新產生"))
                }
            }
            summaryArea
            SectionLabel(text: "筆記與標記", systemImage: "bookmark")
            notesArea
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder private var summaryArea: some View {
        if let text = session.summaryText, !text.isEmpty {
            ScrollView {
                MarkdownLite(text: text, onSeek: { player.seek(to: $0) }).padding(Space.m)
            }
            .frame(maxHeight: 360)
            .card(padding: 0)
        } else {
            VStack(spacing: Space.m) {
                Text("把逐字稿、筆記、投影片文字交給 Claude，產出 TL;DR、重點、行動項與金句。")
                    .font(.system(size: 12)).foregroundStyle(Theme.text3)
                    .multilineTextAlignment(.center)
                CapsuleButton(title: isSummarizing ? "產生中…" : "✨ 產生摘要",
                              systemImage: "sparkles", prominent: true) {
                    Task { await regenerate() }
                }
                .disabled(isSummarizing)
                if let warning = coordinator.settings.summaryReadinessWarning {
                    Text(warning).font(.system(size: 11)).foregroundStyle(Theme.warning)
                }
            }
            .frame(maxWidth: .infinity).card()
        }
    }

    private var notesArea: some View {
        let notes = session.notes.sorted { $0.timestamp < $1.timestamp }
        let markers = session.markers.sorted { $0.timestamp < $1.timestamp }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.s) {
                if notes.isEmpty && markers.isEmpty {
                    Text("沒有筆記或標記。").font(.system(size: 12)).foregroundStyle(Theme.text3)
                }
                ForEach(markers) { m in
                    MarkerRow(marker: m) { player.seek(to: m.timestamp) }
                }
                ForEach(notes) { n in
                    Button { player.seek(to: n.timestamp) } label: {
                        HStack(alignment: .top, spacing: Space.s) {
                            TimeChip(seconds: n.timestamp, highlighted: n.isHighlight)
                                .frame(width: 52, alignment: .leading)
                            Text(n.text).font(.system(size: 12)).foregroundStyle(Theme.text1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Helpers

    private func regenerate() async {
        isSummarizing = true
        await coordinator.generateSummary(for: session)
        isSummarizing = false
    }

    // MARK: Add slides later

    private func importImages() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .png, .jpeg, .tiff, .heic]
        panel.begin { resp in
            guard resp == .OK else { return }
            let images = panel.urls.compactMap { NSImage(contentsOf: $0) }
            let t = player.currentTime
            Task { await coordinator.addImagesLater(to: session, images: images, at: t) }
        }
    }

    private func pickPDF() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.pdf]
        panel.begin { resp in
            guard resp == .OK, let url = panel.url else { return }
            pickedPDF = PickedPDF(url: url)
        }
    }

    private func isCurrent(_ seg: TranscriptSegment) -> Bool {
        player.currentTime >= seg.start && player.currentTime < seg.end
    }

    private func currentSegmentID(_ segs: [TranscriptSegment]) -> PersistentIdentifier? {
        segs.last { $0.start <= player.currentTime }?.persistentModelID
    }

    private func dateString(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = .current
        f.dateFormat = "M/d HH:mm"
        return f.string(from: d)
    }
}

// MARK: - Timeline scrubber

private struct TimelineScrubber: View {
    let current: TimeInterval
    let duration: TimeInterval
    let markers: [TimeInterval]
    let slides: [TimeInterval]
    var chapters: [TimeInterval] = []
    let onSeek: (TimeInterval) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let progress = duration > 0 ? CGFloat(current / duration) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surface2).frame(height: 6)
                Capsule().fill(Theme.accent).frame(width: max(0, progress * w), height: 6)
                // Chapter dividers: thin full-height lines.
                ForEach(Array(chapters.enumerated()), id: \.offset) { _, t in
                    chapterTick(at: t, w: w)
                }
                ForEach(Array(slides.enumerated()), id: \.offset) { _, t in
                    tick(at: t, w: w, color: Theme.info, top: false)
                }
                ForEach(Array(markers.enumerated()), id: \.offset) { _, t in
                    tick(at: t, w: w, color: Theme.accent, top: true)
                }
                Circle().fill(.white).frame(width: 12, height: 12)
                    .shadow(radius: 2)
                    .offset(x: max(0, min(w - 12, progress * w - 6)))
            }
            .frame(maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                guard duration > 0, w > 0 else { return }
                onSeek(Double(max(0, min(1, value.location.x / w))) * duration)
            })
        }
    }

    private func tick(at t: TimeInterval, w: CGFloat, color: Color, top: Bool) -> some View {
        let x = duration > 0 ? CGFloat(t / duration) * w : 0
        return RoundedRectangle(cornerRadius: 1)
            .fill(color)
            .frame(width: 2, height: 12)
            .offset(x: max(0, min(w - 2, x)), y: top ? -8 : 8)
    }

    private func chapterTick(at t: TimeInterval, w: CGFloat) -> some View {
        let x = duration > 0 ? CGFloat(t / duration) * w : 0
        return RoundedRectangle(cornerRadius: 0.5)
            .fill(Theme.text1.opacity(0.55))
            .frame(width: 1.5, height: 16)
            .offset(x: max(0, min(w - 1.5, x)))
    }
}

// MARK: - Identifiable wrapper for sheet(item:)

struct PickedPDF: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - Editable marker row (a renamable bookmark)

private struct MarkerRow: View {
    @Bindable var marker: Marker
    var onJump: () -> Void

    var body: some View {
        HStack(spacing: Space.s) {
            Button(action: onJump) {
                HStack(spacing: Space.xs) {
                    Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Theme.accent)
                    TimeChip(seconds: marker.timestamp, highlighted: true)
                }
            }
            .buttonStyle(.plain)
            .help(String(localized: "跳到這個時間點"))
            TextField("重點標題（可編輯）", text: $marker.label)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text1)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Lightweight markdown renderer (headers / bullets / checkboxes / inline emphasis)

struct MarkdownLite: View {
    let text: String
    var onSeek: ((TimeInterval) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ForEach(Array(text.split(separator: "\n", omittingEmptySubsequences: false).enumerated()), id: \.offset) { _, raw in
                line(String(raw))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tint(Theme.accent)
        .environment(\.openURL, OpenURLAction { url in
            if url.scheme == "ccseek", let host = url.host, let s = Double(host) {
                onSeek?(s)
                return .handled
            }
            return .systemAction
        })
    }

    @ViewBuilder private func line(_ s: String) -> some View {
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("## ") {
            Text(inline(String(trimmed.dropFirst(3))))
                .font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.text1)
                .padding(.top, Space.xs)
        } else if trimmed.hasPrefix("# ") {
            Text(inline(String(trimmed.dropFirst(2))))
                .font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.text1)
        } else if trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("- [x] ") {
            let done = trimmed.hasPrefix("- [x] ")
            HStack(alignment: .top, spacing: Space.s) {
                Image(systemName: done ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12)).foregroundStyle(done ? Theme.accent : Theme.text3)
                Text(inline(String(trimmed.dropFirst(6)))).font(.system(size: 13)).foregroundStyle(Theme.text1)
            }
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .top, spacing: Space.s) {
                Circle().fill(Theme.accent).frame(width: 4, height: 4).padding(.top, 7)
                Text(inline(String(trimmed.dropFirst(2)))).font(.system(size: 13)).foregroundStyle(Theme.text1)
            }
        } else if trimmed == "---" {
            Rectangle().fill(Theme.border).frame(height: 1).padding(.vertical, Space.xs)
        } else if !trimmed.isEmpty {
            Text(inline(trimmed)).font(.system(size: 13)).foregroundStyle(Theme.text2)
        }
    }

    private func inline(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: linkify(s))) ?? AttributedString(s)
    }

    /// Turn mm:ss / h:mm:ss timestamps into tappable ccseek:// links (only when seeking is enabled).
    private func linkify(_ s: String) -> String {
        guard onSeek != nil else { return s }
        let pattern = "(?<![\\d:])(\\d{1,2}:\\d{2}(?::\\d{2})?)(?![\\d:])"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let ns = s as NSString
        var result = ""
        var last = 0
        re.enumerateMatches(in: s, range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let match else { return }
            let r = match.range
            result += ns.substring(with: NSRange(location: last, length: r.location - last))
            let ts = ns.substring(with: r)
            result += "[\(ts)](ccseek://\(Int(Self.parseClock(ts))))"
            last = r.location + r.length
        }
        result += ns.substring(from: last)
        return result
    }

    private static func parseClock(_ s: String) -> Double {
        let parts = s.split(separator: ":").compactMap { Double($0) }
        if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        return 0
    }
}

// MARK: - Slide lightbox

struct SlidePreviewView: View {
    let sessionID: UUID
    let slide: SlideCapture
    var onSeek: (TimeInterval) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var image: NSImage?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.m) {
                Label("投影片 @ \(TimeFmt.clock(slide.timestamp))", systemImage: "rectangle.on.rectangle")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text1)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(Theme.text2)
            }
            .padding(Space.l)
            Divider().overlay(Theme.border)

            ZStack {
                Color.black
                if let image {
                    ZoomableImage(image: image)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !slide.ocrText.isEmpty {
                ScrollView {
                    Text(slide.ocrText)
                        .font(.system(size: 12)).foregroundStyle(Theme.text2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(Space.m)
                }
                .frame(height: 120)
                .background(Theme.surface1)
            }

            Divider().overlay(Theme.border)
            HStack {
                Text("可選取上方 OCR 文字複製").font(.system(size: 11)).foregroundStyle(Theme.text3)
                Spacer()
                CapsuleButton(title: "跳到此刻", systemImage: "arrow.right.to.line", prominent: true) {
                    onSeek(slide.timestamp)
                    dismiss()
                }
            }
            .padding(Space.l)
        }
        .frame(width: 1040, height: 780)
        .background(Theme.base)
        .task(id: slide.imageFileName) {
            image = NSImage(contentsOf: Storage.slideURL(sessionID: sessionID, fileName: slide.imageFileName))
        }
    }
}

// MARK: - Zoomable / pannable image (for the slide lightbox)

private struct ZoomableImage: View {
    let image: NSImage
    @State private var zoom: CGFloat = 1          // 1 = fit-to-window
    @GestureState private var pinch: CGFloat = 1

    private var pixelSize: CGSize {
        if let rep = image.representations.first as? NSBitmapImageRep {
            return CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        }
        return image.size
    }

    var body: some View {
        GeometryReader { geo in
            let fit = min(geo.size.width / max(1, pixelSize.width),
                          geo.size.height / max(1, pixelSize.height))
            let scale = max(0.05, fit * zoom * pinch)
            let w = pixelSize.width * scale
            let h = pixelSize.height * scale
            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                Image(nsImage: image)
                    .interpolation(.high)
                    .resizable()
                    .frame(width: w, height: h)
                    .frame(minWidth: geo.size.width, minHeight: geo.size.height, alignment: .center)
            }
            .gesture(
                MagnificationGesture()
                    .updating($pinch) { value, state, _ in state = value }
                    .onEnded { value in zoom = min(12, max(0.5, zoom * value)) }
            )
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: Space.xs) {
                    zoomButton("符合") { zoom = 1 }
                    zoomButton("100%") { zoom = fit > 0 ? 1 / fit : 1 }
                    zoomButton("−") { zoom = max(0.5, zoom / 1.3) }
                    zoomButton("＋") { zoom = min(12, zoom * 1.3) }
                    // (labels localized via the LocalizedStringKey zoomButton signature)
                }
                .padding(Space.s)
                .background(Theme.surface2.opacity(0.9), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).stroke(Theme.border, lineWidth: 1))
                .padding(Space.m)
            }
        }
    }

    private func zoomButton(_ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text1)
                .padding(.horizontal, Space.s).padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
