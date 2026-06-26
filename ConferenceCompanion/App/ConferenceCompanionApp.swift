import SwiftUI
import SwiftData
import AppKit

@main
struct ConferenceCompanionApp: App {
    @State private var settings: AppSettings
    @State private var coordinator: RecordingCoordinator
    private let container: ModelContainer

    init() {
        let settings = AppSettings()
        _settings = State(initialValue: settings)
        _coordinator = State(initialValue: RecordingCoordinator(settings: settings))
        do {
            container = try ModelContainer(
                for: Session.self, Note.self, SlideCapture.self,
                TranscriptSegment.self, Marker.self, Chapter.self)
        } catch {
            fatalError("無法建立資料庫：\(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(settings)
                .environment(coordinator)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1060, minHeight: 700)
                .tint(Theme.accent)
        }
        .modelContainer(container)
        .windowStyle(.hiddenTitleBar)

        Settings {
            SettingsView()
                .environment(settings)
                .preferredColorScheme(.dark)
                .frame(minWidth: 620, idealWidth: 680, maxWidth: 900,
                       minHeight: 620, idealHeight: 780, maxHeight: .infinity)
                .tint(Theme.accent)
        }
        .windowResizability(.contentSize)

        MenuBarExtra {
            MenuBarContent().environment(coordinator)
        } label: {
            Image(systemName: coordinator.isRecording ? "record.circle.fill" : "waveform")
        }
    }
}

/// Menu-bar dropdown: quick recording status + controls without bringing the window forward.
struct MenuBarContent: View {
    @Environment(RecordingCoordinator.self) private var coordinator

    var body: some View {
        if coordinator.isRecording {
            Text("錄製中 · \(TimeFmt.clock(coordinator.recorder.elapsed))")
            Divider()
            Button(coordinator.recorder.isPaused ? String(localized: "繼續錄製") : String(localized: "暫停")) { coordinator.togglePause() }
            Button("標記重點") { coordinator.addMarker() }
            Button("結束錄製") { Task { await coordinator.stopRecording() } }
        } else {
            Text("Conference Companion")
            Text("沒有進行中的錄製").foregroundStyle(.secondary)
        }
        Divider()
        Button("結束 App") { NSApplication.shared.terminate(nil) }
    }
}
