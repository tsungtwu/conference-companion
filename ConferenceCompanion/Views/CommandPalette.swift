import SwiftUI
import AppKit

/// ⌘K command palette: fuzzy-search actions + sessions, keyboard-driven.
struct CommandPalette: View {
    let sessions: [Session]
    var onNewRecording: () -> Void
    var onOpenSession: (Session) -> Void

    @Environment(RecordingCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var selection = 0
    @FocusState private var focused: Bool

    private var items: [PaletteItem] {
        var result: [PaletteItem] = []

        result.append(PaletteItem(title: String(localized: "開始新錄製"), subtitle: String(localized: "新的議程"), systemImage: "record.circle") {
            dismiss(); onNewRecording()
        })
        if coordinator.isRecording {
            result.append(PaletteItem(title: coordinator.recorder.isPaused ? String(localized: "繼續錄製") : String(localized: "暫停錄製"),
                                      subtitle: String(localized: "目前錄製中"),
                                      systemImage: coordinator.recorder.isPaused ? "play.fill" : "pause.fill") {
                coordinator.togglePause(); dismiss()
            })
            result.append(PaletteItem(title: String(localized: "標記重點"), subtitle: String(localized: "在目前時間插入書籤"), systemImage: "star.fill") {
                coordinator.addMarker(); dismiss()
            })
            result.append(PaletteItem(title: String(localized: "截目前螢幕"), subtitle: String(localized: "線上會議：把畫面存成投影片"), systemImage: "macwindow") {
                dismiss(); Task { await coordinator.captureScreen() }
            })
            result.append(PaletteItem(title: String(localized: "結束錄製"), subtitle: String(localized: "停止並轉逐字稿"), systemImage: "stop.fill") {
                dismiss(); Task { await coordinator.stopRecording() }
            })
        }
        result.append(PaletteItem(title: String(localized: "開啟設定"), subtitle: String(localized: "逐字稿、AI、麥克風…"), systemImage: "gearshape") {
            dismiss(); NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        })

        for s in sessions {
            result.append(PaletteItem(title: s.title, subtitle: sessionSubtitle(s), systemImage: "waveform") {
                dismiss(); onOpenSession(s)
            })
        }

        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return result }
        return result.filter { ($0.title + " " + $0.subtitle).lowercased().contains(q) }
    }

    var body: some View {
        let list = items
        VStack(spacing: 0) {
            HStack(spacing: Space.s) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.text3)
                TextField("輸入指令或議程名稱…", text: $query)
                    .textFieldStyle(.plain).font(.system(size: 15))
                    .foregroundStyle(Theme.text1)
                    .focused($focused)
                    .onSubmit { execute(list) }
                Text("esc").font(.system(size: 10, design: .rounded)).foregroundStyle(Theme.text3)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 4))
            }
            .padding(Space.l)
            Divider().overlay(Theme.border)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        if list.isEmpty {
                            Text("找不到符合的指令或議程")
                                .font(.system(size: 12)).foregroundStyle(Theme.text3)
                                .frame(maxWidth: .infinity).padding(.vertical, Space.xl)
                        }
                        ForEach(Array(list.enumerated()), id: \.offset) { idx, item in
                            row(item, selected: idx == selection)
                                .id(idx)
                                .onTapGesture { item.action() }
                        }
                    }
                    .padding(Space.s)
                }
                .onChange(of: selection) { _, s in
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(s, anchor: .center) }
                }
            }
        }
        .frame(width: 620, height: 440)
        .background(Theme.base)
        .onAppear { focused = true; selection = 0 }
        .onChange(of: query) { _, _ in selection = 0 }
        .onKeyPress(.downArrow) { move(1, list.count); return .handled }
        .onKeyPress(.upArrow) { move(-1, list.count); return .handled }
        .onKeyPress(.escape) { dismiss(); return .handled }
    }

    private func row(_ item: PaletteItem, selected: Bool) -> some View {
        HStack(spacing: Space.m) {
            Image(systemName: item.systemImage)
                .font(.system(size: 13)).foregroundStyle(selected ? Theme.accent : Theme.text2)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text1).lineLimit(1)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle).font(.system(size: 11)).foregroundStyle(Theme.text3).lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.horizontal, Space.m).padding(.vertical, Space.s)
        .background(selected ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: Radius.control))
        .contentShape(Rectangle())
    }

    private func move(_ d: Int, _ count: Int) {
        guard count > 0 else { return }
        selection = (selection + d + count) % count
    }

    private func execute(_ list: [PaletteItem]) {
        guard !list.isEmpty else { return }
        list[min(max(0, selection), list.count - 1)].action()
    }

    private func sessionSubtitle(_ s: Session) -> String {
        var p: [String] = []
        if !s.speaker.isEmpty { p.append(s.speaker) }
        if !s.eventName.isEmpty { p.append(s.eventName) }
        if !s.labels.isEmpty { p.append(s.labels.joined(separator: ", ")) }
        p.append(TimeFmt.clock(s.duration))
        return p.joined(separator: " · ")
    }
}

struct PaletteItem: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let systemImage: String
    let action: () -> Void
}
