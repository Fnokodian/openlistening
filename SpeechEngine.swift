import Foundation
import Speech
import AVFoundation

// Languages handled natively by Apple Speech (high quality)
private let appleSpeechLanguages: Set<String> = ["de", "en", "fr", "es", "it", "pl"]

// MARK: - Engine protocol
protocol SpeechEngineDelegate: AnyObject {
    func speechEngine(_ engine: SpeechEngine, didReceivePartial text: String)
    func speechEngine(_ engine: SpeechEngine, didFinalize text: String)
    func speechEngine(_ engine: SpeechEngine, didFail error: Error)
}

// MARK: - Unified SpeechEngine
@MainActor
class SpeechEngine: NSObject, ObservableObject {

    weak var delegate: SpeechEngineDelegate?

    @Published var isListening = false
    @Published var engineUsed: String = ""
    @Published var partialText: String = ""

    private var appleEngine: AppleSpeechEngine?
    private var selectedLanguage: String = "de"

    /// URL of the audio file recorded during the most recent Apple Speech session.
    /// Whisper path manages its own recording via AudioRecorder.
    private(set) var lastSessionAudioURL: URL?

    // Called once at app start to warm up Apple Speech
    func prepare(language: String) async {
        self.selectedLanguage = language
        if appleSpeechLanguages.contains(language) {
            appleEngine = AppleSpeechEngine()
            appleEngine?.delegate = self
            await appleEngine?.prepare(language: language)
        }
    }

    func usesAppleSpeech(for language: String) -> Bool {
        appleSpeechLanguages.contains(language)
    }

    // Start live listening
    func startListening(language: String) async throws {
        self.selectedLanguage = language
        partialText = ""

        if appleSpeechLanguages.contains(language) {
            engineUsed = "Apple Speech"
            if appleEngine == nil || appleEngine?.currentLanguage != language {
                appleEngine = AppleSpeechEngine()
                appleEngine?.delegate = self
                await appleEngine?.prepare(language: language)
            }
            try await appleEngine?.startListening()
        } else {
            // Whisper: record first, transcribe after stop
            engineUsed = "Whisper"
        }
        isListening = true
    }

    func stopListening() -> URL? {
        isListening = false
        if appleSpeechLanguages.contains(selectedLanguage) {
            let url = appleEngine?.stopListening()
            lastSessionAudioURL = url
            return url
        } else {
            return nil // Caller handles Whisper recording URL separately
        }
    }
}

// MARK: - Apple Speech delegate forwarding
extension SpeechEngine: AppleSpeechEngineDelegate {
    nonisolated func appleSpeech(didReceivePartial text: String) {
        Task { @MainActor in
            self.partialText = text
            self.delegate?.speechEngine(self, didReceivePartial: text)
        }
    }
    nonisolated func appleSpeech(didFinalize text: String) {
        Task { @MainActor in
            self.partialText = text
            self.delegate?.speechEngine(self, didFinalize: text)
        }
    }
    nonisolated func appleSpeech(didFail error: Error) {
        Task { @MainActor in
            self.delegate?.speechEngine(self, didFail: error)
        }
    }
}

// MARK: - Apple Speech Engine
protocol AppleSpeechEngineDelegate: AnyObject {
    func appleSpeech(didReceivePartial text: String)
    func appleSpeech(didFinalize text: String)
    func appleSpeech(didFail error: Error)
}

class AppleSpeechEngine: NSObject {
    weak var delegate: AppleSpeechEngineDelegate?
    private(set) var currentLanguage: String = ""

    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private var isStopping = false
    private var customLanguageModelConfiguration: SFSpeechLanguageModel.Configuration?
    private var medicalSpeechHints: [String] = []

    // Full-session audio capture (mirrors mic buffers to a file alongside the
    // recognition request, so the entire conversation can be re-transcribed
    // after stop instead of relying on the last Apple Speech callback).
    private var sessionAudioFile: AVAudioFile?
    private var sessionAudioURL: URL?

    func prepare(language: String) async {
        currentLanguage = language
        let locale = Locale(identifier: localeID(for: language))
        recognizer = SFSpeechRecognizer(locale: locale)
        recognizer?.defaultTaskHint = .dictation

        // Request permission
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { _ in cont.resume() }
        }

        loadMedicalSpeechHints()

        // Compile the distilled SNOMED/Alpha-ID vocabulary into a Custom
        // Language Model. Without this call, customLanguageModelConfiguration
        // stays nil and only the contextualStrings hints are active.
        if #available(iOS 17.0, *) {
            await prepareMedicalVocabularyModel(locale: locale)
        }
    }

    func startListening() async throws {
        stopListening()

        guard recognizer != nil else {
            throw NSError(domain: "AmbientListening", code: 1, userInfo: [NSLocalizedDescriptionKey: "Spracherkennung konnte nicht initialisiert werden."])
        }
        isStopping = false

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let inputNode = audioEngine.inputNode
        let fmt = inputNode.outputFormat(forBus: 0)

        // Optional safety net: archive the raw mic audio alongside live
        // recognition. The live segment log is the primary source — this CAF
        // is only kept for debug / future re-processing.
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("MedventiSession-\(UUID().uuidString)")
            .appendingPathExtension("caf")
        sessionAudioURL = audioURL
        do {
            sessionAudioFile = try AVAudioFile(
                forWriting: audioURL,
                settings: fmt.settings,
                commonFormat: fmt.commonFormat,
                interleaved: fmt.isInterleaved
            )
        } catch {
            sessionAudioFile = nil
            sessionAudioURL = nil
        }

        // Single audio tap for the whole session. It always feeds the
        // CURRENT recognition request (which is swapped out on every pause
        // boundary by `startNewRecognitionTask`) and mirrors to the archive
        // file. This way no audio is dropped across task restarts.
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: fmt) { [weak self] buf, _ in
            guard let self else { return }
            self.request?.append(buf)
            if let file = self.sessionAudioFile {
                try? file.write(from: buf)
            }
        }

        audioEngine.prepare()
        try audioEngine.start()

        startNewRecognitionTask()
    }

    /// Creates a fresh recognition request/task and wires the callback.
    /// Called once at session start and again whenever Apple Speech finalises
    /// after a pause — so the dictation can continue beyond a single
    /// utterance / the 1-minute task limit.
    private func startNewRecognitionTask() {
        guard let recognizer, !isStopping else { return }

        let newRequest = SFSpeechAudioBufferRecognitionRequest()
        newRequest.shouldReportPartialResults = true
        newRequest.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        newRequest.addsPunctuation = true
        newRequest.contextualStrings = medicalSpeechHints
        if #available(iOS 17.0, *), let customLanguageModelConfiguration {
            newRequest.customizedLanguageModel = customLanguageModelConfiguration
        }

        // Swap the live request BEFORE creating the new task so the tap
        // immediately starts feeding the new request (no gap on restart).
        self.request = newRequest

        self.task = recognizer.recognitionTask(with: newRequest) { [weak self] result, error in
            guard let self else { return }
            if let result {
                let text = result.bestTranscription.formattedString
                if result.isFinal {
                    self.delegate?.appleSpeech(didFinalize: text)
                    // Pause boundary: spin up a new task so the next
                    // utterance is captured too. Hop off the callback
                    // before destroying the task we're inside.
                    if !self.isStopping {
                        DispatchQueue.main.async { [weak self] in
                            self?.startNewRecognitionTask()
                        }
                    }
                } else {
                    self.delegate?.appleSpeech(didReceivePartial: text)
                }
            }
            if let error {
                if self.isStopping || self.isExpectedStopError(error) {
                    return
                }
                // Treat unexpected errors as a pause-boundary too — restart
                // and keep listening rather than killing the whole session.
                self.delegate?.appleSpeech(didFail: error)
                if !self.isStopping {
                    DispatchQueue.main.async { [weak self] in
                        self?.startNewRecognitionTask()
                    }
                }
            }
        }
    }

    @discardableResult
    func stopListening() -> URL? {
        isStopping = true
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        task = nil
        request = nil
        // Release the file handle so the .caf is fully flushed.
        sessionAudioFile = nil
        let url = sessionAudioURL
        sessionAudioURL = nil
        return url
    }

    private func isExpectedStopError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return true
        }
        if nsError.domain == "kAFAssistantErrorDomain" && [1101, 1107, 1110].contains(nsError.code) {
            return true
        }
        if nsError.domain == "SFSpeechErrorDomain" && [1, 203, 216].contains(nsError.code) {
            return true
        }
        return false
    }

    private func loadMedicalSpeechHints() {
        guard medicalSpeechHints.isEmpty,
              let url = Bundle.main.url(forResource: "MedicalSpeechHints", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(MedicalSpeechHintsResource.self, from: data)
        else { return }
        medicalSpeechHints = Array(decoded.contextualStrings.prefix(3000))
    }

    @available(iOS 17.0, *)
    private func prepareMedicalVocabularyModel(locale: Locale) async {
        do {
            guard let sourceURL = Bundle.main.url(forResource: "MedicalVocabulary", withExtension: "json") else { return }

            // Peek the bundle JSON's version so the on-disk CLM cache rotates
            // automatically when we ship a new distilled vocabulary. Otherwise
            // a stale cache from a previous app version would silently win
            // and the new terms wouldn't take effect.
            let bundleData = try Data(contentsOf: sourceURL)
            let stub = (try? JSONDecoder().decode(MedicalVocabularyVersionStub.self, from: bundleData))
            let rawVersion = stub?.version ?? "unknown"
            let vocabVersion = rawVersion.replacingOccurrences(
                of: "[^A-Za-z0-9._-]", with: "_", options: .regularExpression)

            let supportURL = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            // Cache directory is versioned: old caches stay on disk but are
            // not used; iOS can reclaim them under disk pressure.
            let modelDirectory = supportURL
                .appendingPathComponent("MedicalSpeechModel", isDirectory: true)
                .appendingPathComponent(vocabVersion, isDirectory: true)
            try FileManager.default.createDirectory(at: modelDirectory, withIntermediateDirectories: true)

            let assetURL = modelDirectory.appendingPathComponent("MedicalVocabularyTraining.bin")
            let languageModelURL = modelDirectory.appendingPathComponent("MedicalVocabularyLM.bin")
            let vocabularyURL = modelDirectory.appendingPathComponent("MedicalVocabularyVocab.bin")

            let configuration: SFSpeechLanguageModel.Configuration
            if #available(iOS 26.0, *) {
                configuration = SFSpeechLanguageModel.Configuration(
                    languageModel: languageModelURL,
                    vocabulary: vocabularyURL,
                    weight: 0.85
                )
            } else {
                configuration = SFSpeechLanguageModel.Configuration(
                    languageModel: languageModelURL,
                    vocabulary: vocabularyURL
                )
            }

            if !FileManager.default.fileExists(atPath: assetURL.path) {
                try await exportMedicalVocabularyTrainingData(from: sourceURL, to: assetURL, locale: locale)
            }

            if !FileManager.default.fileExists(atPath: languageModelURL.path) ||
                !FileManager.default.fileExists(atPath: vocabularyURL.path) {
                try await prepareCustomLanguageModel(assetURL: assetURL, configuration: configuration)
            }

            customLanguageModelConfiguration = configuration
        } catch {
            customLanguageModelConfiguration = nil
            print("Medical vocabulary CLM skipped: \(error.localizedDescription)")
        }
    }

    @available(iOS 17.0, *)
    private func exportMedicalVocabularyTrainingData(from sourceURL: URL, to assetURL: URL, locale: Locale) async throws {
        let data = try Data(contentsOf: sourceURL)
        let decoded = try JSONDecoder().decode(MedicalVocabularyResource.self, from: data)
        let modelData = SFCustomLanguageModelData(
            locale: locale,
            identifier: "de.medventi.ambient.medical",
            version: decoded.version
        )

        var seen = Set<String>()
        for item in decoded.terms {
            let term = item.term.trimmingCharacters(in: .whitespacesAndNewlines)
            guard term.count >= 3 else { continue }
            let key = term.lowercased()
            guard seen.insert(key).inserted else { continue }
            modelData.insert(phraseCount: SFCustomLanguageModelData.PhraseCount(phrase: term, count: item.source == nil ? 25 : 8))
        }

        for item in decoded.phrases ?? [] {
            let phrase = item.phrase.trimmingCharacters(in: .whitespacesAndNewlines)
            guard phrase.count >= 3 else { continue }
            let key = phrase.lowercased()
            guard seen.insert(key).inserted else { continue }
            modelData.insert(phraseCount: SFCustomLanguageModelData.PhraseCount(phrase: phrase, count: 20))
        }

        try await modelData.export(to: assetURL)
    }

    @available(iOS 17.0, *)
    private func prepareCustomLanguageModel(
        assetURL: URL,
        configuration: SFSpeechLanguageModel.Configuration
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            SFSpeechLanguageModel.prepareCustomLanguageModel(
                for: assetURL,
                configuration: configuration,
                ignoresCache: false
            ) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private func localeID(for code: String) -> String {
        switch code {
        case "de": return "de-DE"
        case "en": return "en-US"
        case "fr": return "fr-FR"
        case "es": return "es-ES"
        case "it": return "it-IT"
        case "pl": return "pl-PL"
        default:   return "de-DE"
        }
    }
}

private struct MedicalVocabularyResource: Decodable {
    let version: String
    let terms: [MedicalVocabularyTerm]
    let phrases: [MedicalVocabularyPhrase]?
}

/// Lightweight decoder for just reading the bundle JSON's version field —
/// used to version the on-disk CLM cache directory.
private struct MedicalVocabularyVersionStub: Decodable {
    let version: String
}

private struct MedicalVocabularyTerm: Decodable {
    let term: String
    let source: String?
}

private struct MedicalVocabularyPhrase: Decodable {
    let phrase: String
}

private struct MedicalSpeechHintsResource: Decodable {
    let contextualStrings: [String]
}
