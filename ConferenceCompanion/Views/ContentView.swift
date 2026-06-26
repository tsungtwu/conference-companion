import SwiftUI
import SwiftData
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(RecordingCoordinator.self) private var coordinator
    @Query(sort: \Session.startedAt, order: .reverse) private var sessions: [Session]

    @State private var selected: Session?
    @State private var showingNewSheet = false
    @State private var showError = false
    @State private var showNotice = false
    @State private var searchText = ""
    @State private var eventFilter = ""
    @State private var showDigest = false
    @State private var digestText: String?
    @State private var digesting = false
    @State private var showPalette = false

    var body: some View {
        NavigationSplitView {
            SidebarView(sessions: sessions, selected: $selected,
                        searchText: $searchText, eventFilter: $eventFilter,
                        onNew: { showingNewSheet = true },
                        onDigest: { runDigest($0) })
            .navigationSplitViewColumnWidth(min: 230, ideal: 270, max: 340)
        } detail: {
            detail
        }
        .task {
            coordinator.attach(context: modelContext)
            await coordinator.recoverInterrupted()
        }
        .sheet(isPresented: $showingNewSheet) {
            NewSessionSheet { title, speaker, room, track, locale, event, labels in
                Task {
                    await coordinator.startNewSession(title: title, speaker: speaker,
                                                      room: room, track: track,
                                                      locale: locale, event: event, labels: labels)
                    selected = coordinator.activeSession
                }
            }
        }
        .sheet(isPresented: $showDigest) {
            DigestView(text: digestText, isLoading: digesting)
        }
        .sheet(isPresented: $showPalette) {
            CommandPalette(sessions: sessions,
                           onNewRecording: { showingNewSheet = true },
                           onOpenSession: { selected = $0 })
                .environment(coordinator)
        }
        .background {
            Button("") { showPalette = true }
                .keyboardShortcut("k", modifiers: .command)
                .hidden()
        }
        .onChange(of: coordinator.isRecording) { _, recording in
            if !recording, let finished = coordinator.lastFinishedSession {
                selected = finished
            }
        }
        .onChange(of: coordinator.lastError) { _, err in showError = err != nil }
        .onChange(of: coordinator.notice) { _, n in showNotice = n != nil }
        .alert("通知", isPresented: $showNotice) {
            Button("好") { coordinator.notice = nil }
        } message: {
            Text(coordinator.notice ?? "")
        }
        .alert("發生問題", isPresented: $showError) {
            if coordinator.lastErrorIsDictation {
                Button("開啟聽寫設定") {
                    openDictationSettings()
                    clearError()
                }
            }
            Button("好", role: .cancel) { clearError() }
        } message: {
            Text(coordinator.lastError ?? "")
        }
    }

    private func runDigest(_ sessions: [Session]) {
        showDigest = true
        digesting = true
        digestText = nil
        Task {
            digestText = await coordinator.generateDigest(of: sessions)
            digesting = false
        }
    }

    private func clearError() {
        coordinator.lastError = nil
        coordinator.lastErrorIsDictation = false
    }

    private func openDictationSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.Keyboard-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.keyboard?Dictation"
        ]
        for s in candidates {
            if let url = URL(string: s), NSWorkspace.shared.open(url) { return }
        }
    }

    @ViewBuilder private var detail: some View {
        if coordinator.isRecording {
            LiveCaptureView()
        } else if let session = selected {
            ReviewView(session: session)
        } else {
            EmptyState(systemImage: "waveform.badge.mic",
                       title: "準備好記錄這場議程了嗎？",
                       message: "按「開始錄製」開錄講者聲音，邊聽邊打筆記、拍投影片、標記重點。結束後自動轉逐字稿並產生摘要。",
                       actionTitle: "開始錄製") {
                showingNewSheet = true
            }
        }
    }
}

// MARK: - New session sheet

struct NewSessionSheet: View {
    var onStart: (_ title: String, _ speaker: String, _ room: String, _ track: String, _ locale: String, _ event: String, _ labels: [String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings

    @State private var title = ""
    @State private var speaker = ""
    @State private var room = ""
    @State private var track = ""
    @State private var event = ""
    @State private var locale = "en-US"
    @State private var micUID = ""
    @State private var inputs: [AudioInputDevice] = []
    @State private var labels: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(spacing: Space.s) {
                RecordingDot(color: Theme.accent)
                Text("新的錄製").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.text1)
            }

            VStack(spacing: Space.m) {
                field("議程名稱", text: $title, placeholder: "例：Opening Keynote — 講者姓名")
                field("講者", text: $speaker, placeholder: "選填")
                HStack(spacing: Space.m) {
                    field("會議室", text: $room, placeholder: "選填")
                    field("Track", text: $track, placeholder: "選填")
                }
                field("活動 / 會議", text: $event, placeholder: "例：GTC 2026（用來分組，選填）")
                HStack(spacing: Space.m) {
                    localePicker
                    micPicker
                }
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("標籤").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text3)
                    LabelEditor(labels: $labels)
                }
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(.plain).foregroundStyle(Theme.text2)
                    .padding(.horizontal, Space.m).padding(.vertical, Space.s)
                CapsuleButton(title: "開始錄製", systemImage: "record.circle", prominent: true) {
                    settings.audioInputUID = micUID
                    onStart(title, speaker, room, track, locale, event, labels)
                    dismiss()
                }
            }
        }
        .padding(Space.xl)
        .frame(width: 480)
        .background(Theme.base)
        .onAppear {
            locale = settings.recognitionLocale
            event = settings.lastEventName
            micUID = settings.audioInputUID
            inputs = AudioInput.devices()
        }
    }

    private var localePicker: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("講者語言（這場）").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text3)
            Picker("", selection: $locale) {
                ForEach(SpeechLocales.all) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .tint(Theme.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var micPicker: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("麥克風").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text3)
            Picker("", selection: $micUID) {
                Text("系統預設").tag("")
                ForEach(inputs) { Text($0.name).tag($0.uid) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .tint(Theme.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func field(_ label: LocalizedStringKey, text: Binding<String>, placeholder: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text3)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .padding(.horizontal, Space.m).padding(.vertical, Space.s)
                .background(Theme.surface1, in: RoundedRectangle(cornerRadius: Radius.control))
                .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(Theme.border, lineWidth: 1))
                .foregroundStyle(Theme.text1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Multi-session digest sheet

struct DigestView: View {
    let text: String?
    let isLoading: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.m) {
                Label("活動總結", systemImage: "sparkles")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text1)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(Theme.text2)
            }
            .padding(Space.l)
            Divider().overlay(Theme.border)

            if isLoading || text == nil {
                VStack(spacing: Space.m) {
                    ProgressView().controlSize(.large)
                    Text("彙整中…（依場次數量與 provider 而定）").font(.system(size: 12)).foregroundStyle(Theme.text3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView { MarkdownLite(text: text ?? "").padding(Space.l) }
            }

            Divider().overlay(Theme.border)
            HStack {
                Spacer()
                if let text, !isLoading {
                    Button("複製") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.text2)
                    .padding(.horizontal, Space.m)
                    CapsuleButton(title: "存成 Markdown…", systemImage: "square.and.arrow.down", prominent: true) {
                        saveMarkdown(text)
                    }
                }
            }
            .padding(Space.l)
        }
        .frame(width: 660, height: 720)
        .background(Theme.base)
    }

    private func saveMarkdown(_ text: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "活動總結.md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.begin { resp in
            guard resp == .OK, let url = panel.url else { return }
            try? text.data(using: .utf8)?.write(to: url)
        }
    }
}
