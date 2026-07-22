import Foundation

struct TranscriptionRecord: Identifiable, Codable {
    var id: UUID = UUID()
    var date: Date = Date()
    var duration: TimeInterval = 0
    var language: String = "de"
    var transcript: String = ""
    var modelUsed: String = "whisper-large-v3"

    // Session references — both files live under
    // <AppSupport>/MedventiTranscriptSessions/<sessionID>/
    var sessionID: UUID? = nil
    var segmentsFileName: String? = nil
    var transcriptFileName: String? = nil

    var formattedDate: String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        f.locale = Locale(identifier: "de_DE")
        return f.string(from: date)
    }

    var formattedDuration: String {
        let mins = Int(duration) / 60
        let secs = Int(duration) % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    var shortPreview: String {
        let words = transcript.split(separator: " ").prefix(12).joined(separator: " ")
        return words + (transcript.split(separator: " ").count > 12 ? "…" : "")
    }
}

// MARK: - Persistence
class TranscriptionStore: ObservableObject {
    @Published var records: [TranscriptionRecord] = []

    private let key = "medventi_transcriptions"

    init() { load() }

    func add(_ record: TranscriptionRecord) {
        records.insert(record, at: 0)
        save()
    }

    func update(id: UUID, mutate: (inout TranscriptionRecord) -> Void) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        mutate(&records[index])
        save()
    }

    func delete(at offsets: IndexSet) {
        records.remove(atOffsets: offsets)
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([TranscriptionRecord].self, from: data)
        else { return }
        records = decoded
    }
}
