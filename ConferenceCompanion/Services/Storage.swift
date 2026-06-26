import Foundation

/// File storage for per-session audio + slide images, under Application Support.
enum Storage {
    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("ConferenceCompanion", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Folder that holds one session's media.
    static func sessionDir(_ id: UUID) -> URL {
        let dir = root.appendingPathComponent(id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func audioURL(sessionID: UUID, fileName: String) -> URL {
        sessionDir(sessionID).appendingPathComponent(fileName)
    }

    static func slideURL(sessionID: UUID, fileName: String) -> URL {
        sessionDir(sessionID).appendingPathComponent(fileName)
    }
}
