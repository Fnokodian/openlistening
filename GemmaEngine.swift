import Foundation
import FoundationModels

enum GemmaError: LocalizedError {
    case unavailable(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason):
            return reason
        case .invalidResponse:
            return "Das lokale Modell hat keine verwertbare Antwort geliefert."
        }
    }
}

@MainActor
class GemmaEngine: ObservableObject {

    // MARK: - State
    @Published var isReady = true
    @Published var isLoading = false
    @Published var downloadProgress: Double = 1
    @Published var isDownloading = false
    @Published var error: String? = nil
    private var contextNonce = UUID()

    static let modelFilename = "apple-foundation-model"

    var modelURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Self.modelFilename)
    }

    var isModelDownloaded: Bool {
        true
    }

    func loadModel() async {
        isReady = true
        error = nil
    }

    func downloadModel() async {
        isReady = true
        isDownloading = false
        downloadProgress = 1
        error = nil
    }

    func resetContext() {
        contextNonce = UUID()
        error = nil
    }

    func generate(systemPrompt: String, transcript: String) async throws -> String {
        guard #available(iOS 26.0, *) else {
            throw GemmaError.unavailable("Lokale KI-Zusammenfassung benötigt iOS 26 oder neuer.")
        }

        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            break
        case .unavailable(let reason):
            throw GemmaError.unavailable(unavailableMessage(for: reason))
        }

        let prompt = """
        NEUE ISOLIERTE SITZUNG: \(contextNonce.uuidString)
        Ignoriere frühere Gespräche, alte Transkripte und alte Zusammenfassungen vollständig.

        Fasse dieses Rohtranskript klinisch zusammen. Nutze nur Informationen aus dem Transkript.
        Erfinde keine Befunde, Diagnosen, Medikamente oder Empfehlungen.

        Rohtranskript:
        \(transcript)
        """

        let session = LanguageModelSession(
            model: model,
            instructions: systemPrompt
        )
        let response = try await session.respond(
            to: prompt,
            options: GenerationOptions(temperature: 0.2, maximumResponseTokens: 1000)
        )

        let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            throw GemmaError.invalidResponse
        }
        return text
    }

    @available(iOS 26.0, *)
    private func unavailableMessage(for reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible:
            return "Dieses Gerät unterstützt Apple Intelligence / Foundation Models nicht."
        case .appleIntelligenceNotEnabled:
            return "Apple Intelligence ist deaktiviert. Bitte in den iOS-Einstellungen aktivieren."
        case .modelNotReady:
            return "Das lokale Apple-Intelligence-Modell ist noch nicht bereit. Bitte kurz warten oder iPhone am Strom/WLAN lassen."
        @unknown default:
            return "Das lokale Apple-Intelligence-Modell ist nicht verfügbar."
        }
    }
}
