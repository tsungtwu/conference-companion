import SwiftUI
import AppKit

struct LiveCaptureView: View {
    @Environment(RecordingCoordinator.self) private var coordinator
    @State private var noteText = ""
    @State private var showCamera = false

    var body: some View {
        if let session = coordinator.activeSession {
            content(session)
                .background(Theme.base)
                .sheet(isPresented: $showCamera) {
                    CameraCaptureView { image in
                        Task { await coordinator.saveSlide(image: image) }
                    }
                }
        } else {
            EmptyState(systemImage: "mic.slash", title: "沒有進行中的錄製", message: "")
        }
    }

    private func content(_ session: Session) -> some View {
        VStack(spacing: 0) {
            topBar(session)
            waveformBar
            if coordinator.recorder.lowSignal { lowSignalBanner }
            Divider().overlay(Theme.border)
            HStack(alignment: .top, spacing: Space.l) {
                leftColumn(session)
                rightColumn(session)
                    .frame(width: 300)
            }
            .padding(Space.l)
            Divider().overlay(Theme.border)
            bottomBar
        }
    }

    // MARK: Top bar

    private func topBar(_ session: Session) -> some View {
        HStack(spacing: Space.m) {
            HStack(spacing: Space.s) {
                RecordingDot()
                Text(coordinator.recorder.isPaused ? String(localized: "已暫停") : "REC")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(coordinator.recorder.isPaused ? Theme.warning : Theme.rec)
            }
            Text(TimeFmt.clock(coordinator.recorder.elapsed))
                .font(.system(size: 30, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.text1)
                .contentTransition(.numericText())

            VStack(alignment: .leading, spacing: 1) {
                Text(session.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text1).lineLimit(1)
                if !session.speaker.isEmpty {
                    Text(session.speaker).font(.system(size: 11)).foregroundStyle(Theme.text3)
                }
            }
            .padding(.leading, Space.s)

            Spacer()

            CapsuleButton(title: coordinator.recorder.isPaused ? "繼續" : "暫停",
                          systemImage: coordinator.recorder.isPaused ? "play.fill" : "pause.fill") {
                coordinator.togglePause()
            }
            CapsuleButton(title: "結束", systemImage: "stop.fill", prominent: true, tint: Theme.rec) {
                Task { await coordinator.stopRecording() }
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
    }

    private var captureSlideMenu: some View {
        Menu {
            Button { showCamera = true } label: { Label("用相機拍（現場）  ⌘P", systemImage: "camera.fill") }
            Button { Task { await coordinator.captureScreen() } } label: { Label("截目前螢幕（線上）  ⌘⇧S", systemImage: "macwindow") }
            Button { Task { await coordinator.captureScreen(afterDelay: 3) } } label: { Label("3 秒後截螢幕（先切到會議視窗）", systemImage: "timer") }
        } label: {
            HStack(spacing: Space.s) {
                Image(systemName: "camera.fill").font(.system(size: 13, weight: .semibold))
                Text("加投影片").font(.system(size: 13, weight: .semibold))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).opacity(0.7)
            }
            .padding(.horizontal, Space.l).padding(.vertical, Space.s + 2)
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(Theme.accent))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var lowSignalBanner: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
            Text("幾乎收不到聲音——確認麥克風來源（AirPods/外接）有沒有選對、是否被靜音。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text1)
            Spacer()
        }
        .padding(.horizontal, Space.l).padding(.vertical, Space.s)
        .background(Theme.warning.opacity(0.14))
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }

    private var waveformBar: some View {
        HStack(spacing: Space.m) {
            WaveformView(samples: coordinator.recorder.waveform, active: !coordinator.recorder.isPaused)
                .frame(height: 56)
            // Instantaneous level meter
            RoundedRectangle(cornerRadius: 3)
                .fill(Theme.surface2)
                .frame(width: 6, height: 56)
                .overlay(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Theme.accent)
                        .frame(height: max(3, CGFloat(coordinator.recorder.level) * 56))
                }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.m)
    }

    // MARK: Left column — transcript note + notes

    private func leftColumn(_ session: Session) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionLabel(text: "即時逐字稿", systemImage: "text.bubble")
            HStack(spacing: Space.s) {
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(Theme.text3)
                Text("逐字稿會在你按「結束」後，於本機自動產生（最省電、不靠會場網路）。")
                    .font(.system(size: 12)).foregroundStyle(Theme.text2)
            }
            .card(padding: Space.m, fill: Theme.surface1)

            SectionLabel(text: "你的筆記", systemImage: "square.and.pencil")
            notesList(session)
            noteInput
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func notesList(_ session: Session) -> some View {
        let notes = session.notes.sorted { $0.timestamp < $1.timestamp }
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.s) {
                    if notes.isEmpty {
                        Text("還沒有筆記。邊聽邊打，按 Enter 送出，會自動蓋上當下時間戳。")
                            .font(.system(size: 12)).foregroundStyle(Theme.text3)
                            .padding(.vertical, Space.m)
                    }
                    ForEach(notes) { note in
                        HStack(alignment: .top, spacing: Space.s) {
                            TimeChip(seconds: note.timestamp, highlighted: note.isHighlight)
                                .frame(width: 52, alignment: .leading)
                            if note.isHighlight {
                                Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Theme.accent)
                            }
                            Text(note.text).font(.system(size: 13)).foregroundStyle(Theme.text1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .id(note.id)
                    }
                }
                .padding(.vertical, Space.xs)
            }
            .frame(maxHeight: .infinity)
            .onChange(of: notes.count) { _, _ in
                if let last = notes.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
        }
    }

    private var noteInput: some View {
        HStack(spacing: Space.s) {
            TextField("輸入筆記…（Enter 送出）", text: $noteText)
                .textFieldStyle(.plain)
                .padding(.horizontal, Space.m).padding(.vertical, Space.s + 1)
                .background(Theme.surface1, in: RoundedRectangle(cornerRadius: Radius.control))
                .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(Theme.border, lineWidth: 1))
                .foregroundStyle(Theme.text1)
                .onSubmit(submitNote)
            Button(action: submitNote) {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.return, modifiers: [])
            .disabled(noteText.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func submitNote() {
        let text = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        coordinator.addNote(text)
        noteText = ""
    }

    // MARK: Right column — slides

    private func rightColumn(_ session: Session) -> some View {
        let slides = session.slides.sorted { $0.timestamp < $1.timestamp }
        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                SectionLabel(text: "投影片", systemImage: "rectangle.on.rectangle")
                Spacer()
                Text("\(slides.count)").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text3)
            }
            ScrollView {
                LazyVStack(spacing: Space.s) {
                    if slides.isEmpty {
                        Text("按 ⌘P 用 iPhone 連續互通相機拍投影幕。")
                            .font(.system(size: 12)).foregroundStyle(Theme.text3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, Space.m)
                    }
                    ForEach(slides) { slide in
                        VStack(alignment: .leading, spacing: 4) {
                            SlideThumbnail(sessionID: session.id, fileName: slide.imageFileName)
                                .frame(height: 110)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: Radius.control))
                                .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(Theme.border, lineWidth: 1))
                            TimeChip(seconds: slide.timestamp)
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: Bottom action bar

    private var bottomBar: some View {
        HStack(spacing: Space.m) {
            captureSlideMenu

            CapsuleButton(title: "標記重點", systemImage: "star.fill", shortcut: "⌘M") {
                coordinator.addMarker()
            }
            .keyboardShortcut("m", modifiers: .command)

            // Hidden controls so ⌘P / ⌘⇧S work app-wide while the window is key.
            Button("") { showCamera = true }
                .keyboardShortcut("p", modifiers: .command).hidden().frame(width: 0, height: 0)
            Button("") { Task { await coordinator.captureScreen() } }
                .keyboardShortcut("s", modifiers: [.command, .shift]).hidden().frame(width: 0, height: 0)

            Spacer()
            Label(coordinator.settings.transcriptionMode == .onDevice ? String(localized: "本機逐字稿") : String(localized: "雲端逐字稿"),
                  systemImage: "waveform")
                .font(.system(size: 11)).foregroundStyle(Theme.text3)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
    }
}

// MARK: - Disk-backed slide thumbnail

struct SlideThumbnail: View {
    let sessionID: UUID
    let fileName: String
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Theme.surface2
                    Image(systemName: "photo").foregroundStyle(Theme.text3)
                }
            }
        }
        .clipped()
        .task(id: fileName) {
            let url = Storage.slideURL(sessionID: sessionID, fileName: fileName)
            image = NSImage(contentsOf: url)
        }
    }
}
