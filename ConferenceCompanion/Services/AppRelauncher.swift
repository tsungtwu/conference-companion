import AppKit

/// Relaunches the app so a changed UI language (written into AppleLanguages) takes effect.
/// macOS resolves the localization bundle at launch, so a fresh process is required.
enum AppRelauncher {
    @MainActor
    static func relaunch() {
        let url = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }
}
