import Foundation
import AppKit
import UniformTypeIdentifiers

/// Builds shareable Markdown from a session and handles copy / save / zip export.
@MainActor
enum ExportService {

    static func buildMarkdown(_ session: Session, imageDir: String? = nil) -> String {
        var md = "# \(session.title)\n\n"
        var meta: [String] = []
        if !session.speaker.isEmpty { meta.append(String(localized: "講者：\(session.speaker)")) }
        if !session.room.isEmpty { meta.append(String(localized: "地點：\(session.room)")) }
        if !session.track.isEmpty { meta.append(String(localized: "Track：\(session.track)")) }
        if !session.eventName.isEmpty { meta.append(String(localized: "活動：\(session.eventName)")) }
        if !session.labels.isEmpty { meta.append(String(localized: "標籤：\(session.labels.joined(separator: ", "))")) }
        meta.append(String(localized: "時長：\(TimeFmt.clock(session.duration))"))
        meta.append(String(localized: "日期：\(dateString(session.startedAt))"))
        md += meta.joined(separator: " · ") + "\n\n"

        if let summary = session.summaryText, !summary.isEmpty {
            md += summary + "\n\n---\n\n"
        }

        let chapters = session.chapters.sorted { $0.timestamp < $1.timestamp }
        if !chapters.isEmpty {
            md += String(localized: "## 🔖 章節\n")
            for c in chapters { md += "- \(TimeFmt.clock(c.timestamp)) \(c.title)\n" }
            md += "\n"
        }

        let highlights = session.notes.filter { $0.isHighlight }.sorted { $0.timestamp < $1.timestamp }
        let markers = session.markers.sorted { $0.timestamp < $1.timestamp }
        if !highlights.isEmpty || !markers.isEmpty {
            md += String(localized: "## ⭐ 重點時刻\n")
            for h in highlights { md += "- [\(TimeFmt.clock(h.timestamp))] \(h.text)\n" }
            for m in markers { md += "- [\(TimeFmt.clock(m.timestamp))] \(m.label)\n" }
            md += "\n"
        }

        let notes = session.notes.sorted { $0.timestamp < $1.timestamp }
        if !notes.isEmpty {
            md += String(localized: "## 📝 我的筆記\n")
            for n in notes { md += "- [\(TimeFmt.clock(n.timestamp))] \(n.isHighlight ? "⭐ " : "")\(n.text)\n" }
            md += "\n"
        }

        let slides = session.slides.sorted { $0.timestamp < $1.timestamp }
        if !slides.isEmpty {
            md += String(localized: "## 🖼 投影片（\(slides.count)）\n")
            for s in slides {
                if let imageDir {
                    md += "**\(TimeFmt.clock(s.timestamp))**\n\n![slide](\(imageDir)/\(s.imageFileName))\n\n"
                } else {
                    md += "- \(TimeFmt.clock(s.timestamp))：\(s.imageFileName)\n"
                }
                if !s.ocrText.isEmpty {
                    let snippet = s.ocrText.split(separator: "\n").prefix(4).joined(separator: " / ")
                    md += "> \(snippet)\n\n"
                }
            }
            md += "\n"
        }

        let segs = session.segments.sorted { $0.start < $1.start }
        if !segs.isEmpty {
            md += String(localized: "## 🗣 逐字稿\n")
            for s in segs { md += "**[\(TimeFmt.clock(s.start))]** \(s.text)\n\n" }
        }
        return md
    }

    static func copyToPasteboard(_ session: Session) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(buildMarkdown(session), forType: .string)
    }

    /// Export a .zip bundle: recap.md (with embedded image links) + an images/ folder.
    static func exportBundle(_ session: Session) {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("cc-export-\(UUID().uuidString)", isDirectory: true)
        let folderName = sanitized(session.title)
        let root = work.appendingPathComponent(folderName, isDirectory: true)
        let imagesDir = root.appendingPathComponent("images", isDirectory: true)
        try? fm.createDirectory(at: imagesDir, withIntermediateDirectories: true)

        for s in session.slides {
            let src = Storage.slideURL(sessionID: session.id, fileName: s.imageFileName)
            if fm.fileExists(atPath: src.path) {
                try? fm.copyItem(at: src, to: imagesDir.appendingPathComponent(s.imageFileName))
            }
        }
        let md = buildMarkdown(session, imageDir: "images")
        try? md.data(using: .utf8)?.write(to: root.appendingPathComponent("recap.md"))

        // Zip the folder via NSFileCoordinator(.forUploading).
        var zipURL: URL?
        var coordErr: NSError?
        NSFileCoordinator().coordinate(readingItemAt: root, options: .forUploading, error: &coordErr) { zipped in
            let dest = fm.temporaryDirectory.appendingPathComponent("\(folderName)-\(UUID().uuidString).zip")
            try? fm.copyItem(at: zipped, to: dest)
            zipURL = dest
        }
        guard let zipURL else { return }

        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(folderName).zip"
        panel.allowedContentTypes = [.zip]
        panel.begin { resp in
            guard resp == .OK, let dest = panel.url else { try? fm.removeItem(at: work); return }
            try? fm.removeItem(at: dest)
            try? fm.copyItem(at: zipURL, to: dest)
            try? fm.removeItem(at: work)
            try? fm.removeItem(at: zipURL)
        }
    }

    static func saveMarkdown(_ session: Session) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = sanitized(session.title) + ".md"
        panel.allowedContentTypes = [.init(filenameExtension: "md") ?? .plainText]
        panel.begin { resp in
            guard resp == .OK, let url = panel.url else { return }
            try? buildMarkdown(session).data(using: .utf8)?.write(to: url)
        }
    }

    private static func sanitized(_ s: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        return s.components(separatedBy: invalid).joined(separator: "-")
    }

    private static func dateString(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = .current
        f.dateFormat = "yyyy/M/d HH:mm"
        return f.string(from: d)
    }
}
