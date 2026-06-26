import Foundation
import ScreenCaptureKit
import AppKit
import CoreGraphics

/// Capture a full-resolution screenshot of the main display (for online meetings).
enum ScreenCaptureService {
    static func captureMainDisplay() async throws -> NSImage {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw CaptureError.notAuthorized
        }
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() })
                ?? content.displays.first else {
            throw CaptureError.noDisplay
        }

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        if let mode = CGDisplayCopyDisplayMode(display.displayID) {
            config.width = mode.pixelWidth
            config.height = mode.pixelHeight
        } else {
            config.width = display.width
            config.height = display.height
        }
        config.showsCursor = false

        let cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    enum CaptureError: LocalizedError {
        case noDisplay, notAuthorized
        var errorDescription: String? {
            switch self {
            case .noDisplay: return String(localized: "找不到可截取的螢幕。")
            case .notAuthorized:
                return String(localized: "需要「螢幕錄製」權限：系統設定 ▸ 隱私權與安全性 ▸ 螢幕錄製，開啟後重啟 App 再試。")
            }
        }
    }
}
