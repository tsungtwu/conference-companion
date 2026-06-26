import Foundation
import SwiftData

// MARK: - Session

@Model
final class Session {
    var id: UUID
    var title: String
    var speaker: String
    var room: String
    var track: String
    var startedAt: Date
    var duration: TimeInterval          // seconds; filled in when recording stops
    var audioFileName: String?          // file name inside the session folder
    var recognitionLocale: String = "en-US"   // BCP-47 speech-recognition locale for THIS talk
    var summaryText: String?            // AI summary (markdown)
    var transcriptionStatus: String     // "none" | "pending" | "running" | "done" | "failed"
    var isComplete: Bool = true         // false while recording; if still false on launch → crash recovery
    var eventName: String = ""          // optional grouping, e.g. "GTC 2026"
    var labels: [String] = []           // free-form tags, addable before or after

    @Relationship(deleteRule: .cascade, inverse: \Note.session)
    var notes: [Note] = []
    @Relationship(deleteRule: .cascade, inverse: \SlideCapture.session)
    var slides: [SlideCapture] = []
    @Relationship(deleteRule: .cascade, inverse: \TranscriptSegment.session)
    var segments: [TranscriptSegment] = []
    @Relationship(deleteRule: .cascade, inverse: \Marker.session)
    var markers: [Marker] = []
    @Relationship(deleteRule: .cascade, inverse: \Chapter.session)
    var chapters: [Chapter] = []

    init(title: String = String(localized: "未命名議程"),
         speaker: String = "",
         room: String = "",
         track: String = "",
         recognitionLocale: String = "en-US",
         startedAt: Date = .now) {
        self.id = UUID()
        self.title = title
        self.speaker = speaker
        self.room = room
        self.track = track
        self.recognitionLocale = recognitionLocale
        self.startedAt = startedAt
        self.duration = 0
        self.transcriptionStatus = "none"
    }
}

// MARK: - Note

@Model
final class Note {
    var id: UUID
    var timestamp: TimeInterval    // seconds into the session
    var text: String
    var isHighlight: Bool
    var session: Session?

    init(timestamp: TimeInterval, text: String, isHighlight: Bool = false) {
        self.id = UUID()
        self.timestamp = timestamp
        self.text = text
        self.isHighlight = isHighlight
    }
}

// MARK: - Slide capture

@Model
final class SlideCapture {
    var id: UUID
    var timestamp: TimeInterval
    var imageFileName: String      // file name inside the session folder
    var ocrText: String
    var session: Session?

    init(timestamp: TimeInterval, imageFileName: String, ocrText: String = "") {
        self.id = UUID()
        self.timestamp = timestamp
        self.imageFileName = imageFileName
        self.ocrText = ocrText
    }
}

// MARK: - Transcript segment

@Model
final class TranscriptSegment {
    var id: UUID
    var start: TimeInterval
    var end: TimeInterval
    var text: String
    var source: String   // "ondevice" | "cloud"
    var session: Session?

    init(start: TimeInterval, end: TimeInterval, text: String, source: String = "ondevice") {
        self.id = UUID()
        self.start = start
        self.end = end
        self.text = text
        self.source = source
    }
}

// MARK: - Chapter (AI-generated section, YouTube-style)

@Model
final class Chapter {
    var id: UUID
    var timestamp: TimeInterval
    var title: String
    var session: Session?

    init(timestamp: TimeInterval, title: String) {
        self.id = UUID()
        self.timestamp = timestamp
        self.title = title
    }
}

// MARK: - Marker (重點書籤)

@Model
final class Marker {
    var id: UUID
    var timestamp: TimeInterval
    var label: String
    var session: Session?

    init(timestamp: TimeInterval, label: String = String(localized: "重點")) {
        self.id = UUID()
        self.timestamp = timestamp
        self.label = label
    }
}
