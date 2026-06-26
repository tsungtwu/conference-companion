import SwiftUI
import SwiftData

struct SidebarView: View {
    let sessions: [Session]
    @Binding var selected: Session?
    @Binding var searchText: String
    @Binding var eventFilter: String
    var onNew: () -> Void
    var onDigest: ([Session]) -> Void

    @Environment(RecordingCoordinator.self) private var coordinator

    private var events: [String] {
        Array(Set(sessions.map { $0.eventName }.filter { !$0.isEmpty })).sorted()
    }

    private var filtered: [Session] {
        sessions.filter { s in
            (eventFilter.isEmpty || s.eventName == eventFilter) && matches(s, searchText)
        }
    }

    private func matches(_ s: Session, _ q: String) -> Bool {
        let query = q.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return true }
        var hay = [s.title, s.speaker, s.room, s.track, s.eventName]
        hay += s.labels
        hay += s.notes.map { $0.text }
        hay += s.markers.map { $0.label }
        hay += s.segments.map { $0.text }
        hay += s.slides.map { $0.ocrText }
        return hay.contains { $0.lowercased().contains(query) }
    }

    private var groups: [(day: Date, items: [Session])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: filtered) { cal.startOfDay(for: $0.startedAt) }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0]!.sorted { $0.startedAt > $1.startedAt }) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            searchFilterBar
            List(selection: $selected) {
                ForEach(groups, id: \.day) { group in
                    Section(dayLabel(group.day)) {
                        ForEach(group.items) { session in
                            SessionRow(session: session,
                                       isRecording: coordinator.isRecording && coordinator.activeSession?.id == session.id)
                            .tag(session)
                            .contextMenu {
                                Button(role: .destructive) {
                                    if selected?.id == session.id { selected = nil }
                                    coordinator.deleteSession(session)
                                } label: { Label("刪除這場", systemImage: "trash") }
                                .disabled(coordinator.isRecording && coordinator.activeSession?.id == session.id)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            footer
        }
        .background(Theme.base)
    }

    private var header: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 18))
                .foregroundStyle(Theme.accent)
            Text("Conference Companion")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.text1)
            Spacer()
            Button(action: onNew) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)
            .help(String(localized: "開始新錄製"))
            .disabled(coordinator.isRecording)
        }
        .padding(.horizontal, Space.m)
        .padding(.top, 28)        // clear the floating traffic-light controls
        .padding(.bottom, Space.m)
    }

    private var searchFilterBar: some View {
        VStack(spacing: Space.s) {
            HStack(spacing: Space.xs) {
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Theme.text3)
                TextField("搜尋標題 / 筆記 / 逐字稿…", text: $searchText)
                    .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(Theme.text1)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(Theme.text3)
                }
            }
            .padding(.horizontal, Space.s).padding(.vertical, 5)
            .background(Theme.surface1, in: RoundedRectangle(cornerRadius: Radius.control))
            .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(Theme.border, lineWidth: 1))

            if !events.isEmpty {
                Picker("", selection: $eventFilter) {
                    Text("全部活動").tag("")
                    ForEach(events, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().pickerStyle(.menu).tint(Theme.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, Space.m)
        .padding(.bottom, Space.s)
    }

    private var footer: some View {
        HStack(spacing: Space.s) {
            SettingsLink {
                Label("設定", systemImage: "gearshape")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text2)
            }
            .buttonStyle(.plain)
            Spacer()
            Button { onDigest(filtered) } label: {
                Image(systemName: "sparkles.rectangle.stack").font(.system(size: 13))
            }
            .buttonStyle(.plain).foregroundStyle(Theme.text2)
            .help(String(localized: "把目前清單（可先用活動/搜尋篩選）彙整成一份總結"))
            .disabled(filtered.isEmpty)
            Text("\(filtered.count) 場")
                .font(.system(size: 11)).foregroundStyle(Theme.text3)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .overlay(Rectangle().fill(Theme.border).frame(height: 1), alignment: .top)
    }

    private func dayLabel(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return String(localized: "今天") }
        if cal.isDateInYesterday(date) { return String(localized: "昨天") }
        let f = DateFormatter()
        f.locale = .current
        f.setLocalizedDateFormatFromTemplate("EEEEMMMd")
        return f.string(from: date)
    }
}

private struct SessionRow: View {
    let session: Session
    let isRecording: Bool

    var body: some View {
        HStack(spacing: Space.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text1)
                    .lineLimit(1)
                HStack(spacing: Space.xs) {
                    if !session.speaker.isEmpty {
                        Text(session.speaker).lineLimit(1)
                    }
                    if !session.room.isEmpty {
                        Text("· \(session.room)").lineLimit(1)
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(Theme.text3)
                if !session.labels.isEmpty {
                    LabelChips(labels: session.labels)
                }
            }
            Spacer(minLength: Space.xs)
            if isRecording {
                RecordingDot()
            } else {
                Text(TimeFmt.clock(session.duration))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.text3)
            }
        }
        .padding(.vertical, 3)
    }
}
