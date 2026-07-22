import Foundation

// MARK: - Segment model
struct TranscriptSegment: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var start: TimeInterval   // seconds from session start
    var end: TimeInterval?    // seconds from session start, optional
    var text: String
    var source: String        // "apple-speech" | "whisper" | etc.
    var isFinal: Bool
}

// MARK: - Persistence helper
enum SessionTranscriptStore {

    private static var rootDirectory: URL {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("MedventiTranscriptSessions", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func sessionDirectory(sessionID: UUID) -> URL {
        let dir = rootDirectory.appendingPathComponent(sessionID.uuidString, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    @discardableResult
    static func saveSegments(_ segments: [TranscriptSegment], sessionID: UUID) -> String? {
        let url = sessionDirectory(sessionID: sessionID).appendingPathComponent("segments.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(segments) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return "segments.json"
        } catch {
            return nil
        }
    }

    @discardableResult
    static func saveTranscript(_ transcript: String, sessionID: UUID) -> String? {
        let url = sessionDirectory(sessionID: sessionID).appendingPathComponent("transcript.txt")
        do {
            try transcript.write(to: url, atomically: true, encoding: .utf8)
            return "transcript.txt"
        } catch {
            return nil
        }
    }

    static func loadSegments(sessionID: UUID) -> [TranscriptSegment]? {
        let url = sessionDirectory(sessionID: sessionID).appendingPathComponent("segments.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode([TranscriptSegment].self, from: data)
    }

    static func loadTranscript(sessionID: UUID) -> String? {
        let url = sessionDirectory(sessionID: sessionID).appendingPathComponent("transcript.txt")
        return try? String(contentsOf: url, encoding: .utf8)
    }
}

// MARK: - Merging
extension Array where Element == TranscriptSegment {
    /// Chronologically merge segments into one transcript string.
    func mergedTranscript() -> String {
        sorted { $0.start < $1.start }
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
