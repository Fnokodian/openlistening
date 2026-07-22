import Foundation
import WhisperKit

enum AmbientState: Equatable {
    case idle
    case loadingModel
    case ready
    case listening
    case transcribing      // Whisper post-processing
    case summarizing
    case done
    case error(String)
}

@MainActor
class AmbientViewModel: ObservableObject {
    // MARK: - Published state
    @Published var state: AmbientState = .idle

    // Live preview text shown while the user is talking. Sourced from Apple
    // Speech partials/finals. NEVER used as the final transcript / summary
    // input — it can lose history when Apple Speech finalises mid-session.
    @Published var liveText: String = ""

    // Final, merged transcript covering the WHOLE session. Built only after
    // stop from the captured audio file (Whisper) or, as a fallback, from the
    // accumulated Apple Speech finalised segments.
    @Published var finalTranscript: String = ""

    @Published var engineLabel: String = ""
    @Published var audioLevel: Float = 0
    @Published var draftTranscript: String = ""

    // Full chronological segment list for the current/most recent session.
    @Published var transcriptSegments: [TranscriptSegment] = []

    // Current session identifier (created on start).
    @Published var currentSessionID: UUID?

    // Persisted file names (within the session directory) for the most
    // recently completed session — referenced by saved history records.
    @Published var currentSegmentsFileName: String?
    @Published var currentTranscriptFileName: String?

    private let draftTranscriptKey = "medventi_current_raw_transcript_draft"

    // MARK: - Sub-engines
    let speechEngine = SpeechEngine()
    var summaryEngine = SummaryEngine()
    private var whisperKit: WhisperKit?
    private var audioRecorder: AudioRecorder?    // for Whisper languages

    // Session bookkeeping
    private var sessionStartDate: Date?

    // Apple Speech finalised chunks (live/debug log). Only consulted as a
    // FALLBACK when Whisper isn't available — never as the primary source.
    private var appleSpeechSegmentLog: [TranscriptSegment] = []
    private var lastApplePartialText: String = ""

    // MARK: - Language
    var selectedLanguage: String = "de" {
        didSet { engineLabel = engineDescription }
    }

    var engineDescription: String {
        speechEngine.usesAppleSpeech(for: selectedLanguage)
            ? "Apple Speech + CLM"
            : "Whisper large-v3"
    }

    let supportedLanguages: [(code: String, name: String)] = [
        ("de", "🇩🇪 Deutsch"),
        ("en", "🇬🇧 English"),
        ("fr", "🇫🇷 Français"),
        ("es", "🇪🇸 Español"),
        ("it", "🇮🇹 Italiano"),
        ("pl", "🇵🇱 Polski"),
        ("tr", "🇹🇷 Türkçe"),
        ("ar", "🇸🇦 العربية"),
        ("ru", "🇷🇺 Русский"),
        ("uk", "🇺🇦 Українська"),
    ]

    // MARK: - Init
    init() {
        speechEngine.delegate = self
        engineLabel = engineDescription
        draftTranscript = UserDefaults.standard.string(forKey: draftTranscriptKey) ?? ""
        liveText = draftTranscript
    }

    // MARK: - Model loading
    func loadModels() async {
        state = .loadingModel
        // Warm up Apple Speech for default language
        await speechEngine.prepare(language: selectedLanguage)

        // Load WhisperKit in background (used for non-Apple languages)
        Task.detached(priority: .background) { [weak self] in
            guard let self else { return }
            do {
                let wk = try await WhisperKit(WhisperKitConfig(
                    model: "openai/whisper-tiny",  // TODO: whisper-large-v3 für Produktion
                    computeOptions: ModelComputeOptions(
                        audioEncoderCompute: .cpuAndNeuralEngine,
                        textDecoderCompute: .cpuAndNeuralEngine
                    ),
                    verbose: false,
                    logLevel: .none,
                    prewarm: true,
                    load: true,
                    download: true
                ))
                await MainActor.run { self.whisperKit = wk }
            } catch {
                // Whisper unavailable — Apple Speech languages still work
                print("WhisperKit load failed: \(error)")
            }
        }

        state = .ready
    }

    // MARK: - Listening control
    func startListening() async {
        guard state == .ready || state == .done else { return }

        // 1. New session id — the entire start-to-stop interval is the unit.
        let sessionID = UUID()
        currentSessionID = sessionID
        sessionStartDate = Date()

        // 2. Reset all transcript / segment state.
        liveText = ""
        finalTranscript = ""
        draftTranscript = ""
        transcriptSegments = []
        currentSegmentsFileName = nil
        currentTranscriptFileName = nil
        appleSpeechSegmentLog = []
        lastApplePartialText = ""
        UserDefaults.standard.removeObject(forKey: draftTranscriptKey)
        summaryEngine.resetContext()

        do {
            if speechEngine.usesAppleSpeech(for: selectedLanguage) {
                // Apple Speech path also records the full session audio to a
                // file (managed inside AppleSpeechEngine) so we can re-run
                // transcription on the complete recording after stop.
                try await speechEngine.startListening(language: selectedLanguage)
            } else {
                // Whisper path: dedicated AVAudioRecorder.
                audioRecorder = AudioRecorder()
                try await audioRecorder?.start()
                engineLabel = "Whisper large-v3"
            }
            state = .listening
        } catch {
            state = .error("Mikrofon-Zugriff fehlgeschlagen: \(error.localizedDescription)")
        }
    }

    func stopListening() async {
        guard state == .listening else { return }

        // Flush any in-flight Apple Speech partial as a final segment so the
        // fallback log always reflects everything heard during the session.
        flushTrailingApplePartial()

        if speechEngine.usesAppleSpeech(for: selectedLanguage) {
            // Returns the full session audio file written via the engine tap.
            let audioURL = speechEngine.stopListening()
            state = .transcribing
            await buildFinalTranscriptFromSession(audioURL: audioURL)
        } else {
            // Whisper-only path.
            audioRecorder?.stop()
            guard let url = audioRecorder?.recordingURL else {
                state = .error("Keine Aufnahme gefunden.")
                return
            }
            state = .transcribing
            await buildFinalTranscriptFromSession(audioURL: url)
        }
    }

    // MARK: - Final transcript construction
    //
    // Single entry point for producing the final transcript after stop.
    // 1) Try Whisper on the complete recorded audio file.
    // 2) Fall back to the accumulated Apple Speech finalised segment log.
    // 3) Build segments → merged transcript → persist → summarise.
    private func buildFinalTranscriptFromSession(audioURL: URL?) async {
        var segments: [TranscriptSegment] = []
        let usesApple = speechEngine.usesAppleSpeech(for: selectedLanguage)

        if usesApple {
            // Apple Speech path: every utterance Apple finalised across
            // pauses (auto-restart) is already in the live segment log.
            segments = appleSpeechSegmentLog
        } else if let url = audioURL, let wk = whisperKit {
            // Non-Apple languages: WhisperKit on the complete m4a file.
            segments = await transcribeFullAudioWithWhisper(url: url, wk: wk)
        }

        // Sort chronologically and build the merged transcript.
        let sorted = segments.sorted { $0.start < $1.start }
        transcriptSegments = sorted
        let merged = sorted.mergedTranscript()
        finalTranscript = merged
        draftTranscript = merged
        UserDefaults.standard.set(merged, forKey: draftTranscriptKey)

        // Persist segments JSON + merged transcript text under the session id.
        if let sessionID = currentSessionID {
            currentSegmentsFileName = SessionTranscriptStore.saveSegments(sorted, sessionID: sessionID)
            currentTranscriptFileName = SessionTranscriptStore.saveTranscript(merged, sessionID: sessionID)
        }

        await summarize()
    }

    private func transcribeFullAudioWithWhisper(url: URL, wk: WhisperKit) async -> [TranscriptSegment] {
        do {
            let options = DecodingOptions(
                task: .transcribe,
                language: selectedLanguage,
                temperature: 0,
                skipSpecialTokens: true,
                withoutTimestamps: false,
                chunkingStrategy: .vad
            )
            let results = try await wk.transcribe(audioPath: url.path, decodeOptions: options)

            // Convert every Whisper segment (across all chunks) into a
            // TranscriptSegment so the chronological order survives merge.
            var converted: [TranscriptSegment] = []
            for result in results {
                for seg in result.segments {
                    let text = seg.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { continue }
                    converted.append(TranscriptSegment(
                        createdAt: Date(),
                        start: TimeInterval(seg.start),
                        end: TimeInterval(seg.end),
                        text: text,
                        source: "whisper",
                        isFinal: true
                    ))
                }
            }

            // If Whisper returned a non-segmented result (no segments array
            // populated), keep the top-level text as one final segment so
            // nothing is dropped.
            if converted.isEmpty {
                let joined = results
                    .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                if !joined.isEmpty {
                    converted.append(TranscriptSegment(
                        createdAt: Date(),
                        start: 0,
                        end: nil,
                        text: joined,
                        source: "whisper",
                        isFinal: true
                    ))
                }
            }
            return converted
        } catch {
            print("Whisper full-session transcription failed: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - Summarization
    private func summarize() async {
        state = .summarizing
        // IMPORTANT: only the merged full-session transcript is ever passed in.
        await summaryEngine.summarize(transcript: finalTranscript)
        state = .done
    }

    /// Called from the format picker AFTER the new format has been set.
    /// Switching the format once a session is done means the user wants to
    /// START A NEW RECORDING in that format — not re-summarize the old
    /// transcript. The completed session was already auto-saved to history,
    /// so we simply reset and get ready for the next session.
    func startFreshSessionIfDone() {
        guard state == .done else { return }
        reset()
    }

    func reset() {
        liveText = ""
        finalTranscript = ""
        draftTranscript = ""
        transcriptSegments = []
        appleSpeechSegmentLog = []
        lastApplePartialText = ""
        currentSessionID = nil
        currentSegmentsFileName = nil
        currentTranscriptFileName = nil
        sessionStartDate = nil
        UserDefaults.standard.removeObject(forKey: draftTranscriptKey)
        summaryEngine.resetContext()
        state = .ready
        audioRecorder?.reset()
        audioRecorder = nil
    }

    // MARK: - Apple Speech segment bookkeeping (fallback source only)
    private func appendAppleFinalizedSegment(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let start = sessionStartDate.map { Date().timeIntervalSince($0) } ?? 0
        appleSpeechSegmentLog.append(TranscriptSegment(
            createdAt: Date(),
            start: start,
            end: nil,
            text: trimmed,
            source: "apple-speech",
            isFinal: true
        ))
    }

    private func flushTrailingApplePartial() {
        let pending = lastApplePartialText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !pending.isEmpty else { return }
        // Don't double-store if the latest partial is already covered by the
        // last finalised entry.
        if let last = appleSpeechSegmentLog.last, last.text == pending { return }
        appendAppleFinalizedSegment(pending)
        lastApplePartialText = ""
    }
}

// MARK: - SpeechEngine delegate
//
// Apple Speech callbacks feed the segment log (source of truth for the final
// transcript) and the live preview. Because Apple Speech finalises on every
// pause and we auto-restart, BOTH the preview and the final transcript must
// concatenate all utterances across pauses — otherwise only the current
// utterance is ever shown / evaluated.
extension AmbientViewModel: SpeechEngineDelegate {
    nonisolated func speechEngine(_ engine: SpeechEngine, didReceivePartial text: String) {
        Task { @MainActor in
            self.handleAppleSpeechPartial(text)
        }
    }
    nonisolated func speechEngine(_ engine: SpeechEngine, didFinalize text: String) {
        Task { @MainActor in
            self.handleAppleSpeechFinal(text)
        }
    }
    nonisolated func speechEngine(_ engine: SpeechEngine, didFail error: Error) {
        Task { @MainActor in self.state = .error(error.localizedDescription) }
    }
}

private extension AmbientViewModel {
    /// Apple Speech does NOT reliably emit `isFinal` between utterances during
    /// a continuous dictation session — it just resets `bestTranscription`
    /// silently after pauses, so each `formattedString` only covers the
    /// CURRENT utterance, not the whole session. We detect that reset here:
    /// if the new partial no longer contains the previous one as a prefix
    /// (and the previous one wasn't shrinking-correction), the previous
    /// partial is an utterance boundary and gets stored as a finalised
    /// segment so it survives into the final transcript.
    func handleAppleSpeechPartial(_ text: String) {
        let trimmedNew = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPrev = lastApplePartialText.trimmingCharacters(in: .whitespacesAndNewlines)

        if !trimmedPrev.isEmpty,
           trimmedPrev.count >= 3,
           !isExtensionOrCorrection(of: trimmedPrev, to: trimmedNew) {
            // Utterance boundary detected — preserve the previous one.
            appendAppleFinalizedSegment(trimmedPrev)
        }

        lastApplePartialText = text
        liveText = composeLivePreview(currentPartial: text)
    }

    /// On the rare path where Apple does emit `isFinal`, store the segment
    /// directly. Dedup against the most recent segment to avoid double-saving
    /// the same utterance that may have already been captured via partial
    /// reset detection.
    func handleAppleSpeechFinal(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let alreadyStored = appleSpeechSegmentLog.last?.text == trimmed
            if !alreadyStored {
                appendAppleFinalizedSegment(text)
            }
        }
        lastApplePartialText = ""
        liveText = composeLivePreview(currentPartial: "")
    }

    /// True if `new` is the same utterance as `prev` (a normal Apple Speech
    /// growth step or in-utterance correction). False means Apple started a
    /// fresh utterance and we must persist `prev` as a finalised segment.
    ///
    /// Conservative rules:
    ///   • Empty new       → ignore (same).
    ///   • new grows       → same.
    ///   • new shrinks but stays at least half the length of prev → same
    ///     (mid-utterance correction Apple sometimes performs).
    ///   • Otherwise (drastic shrink or divergent text) → new utterance.
    func isExtensionOrCorrection(of prev: String, to new: String) -> Bool {
        let p = prev.lowercased()
        let n = new.lowercased()
        if n.isEmpty { return true }
        if n.hasPrefix(p) { return true }       // growth
        return n.count * 2 >= p.count           // small shrink only
    }

    /// Live preview = all finalised utterances so far + the current partial.
    /// Without this concatenation the UI would reset to the latest utterance
    /// after every pause, because the new recognition task starts fresh.
    func composeLivePreview(currentPartial: String) -> String {
        let finalisedSoFar = appleSpeechSegmentLog
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let trimmedPartial = currentPartial.trimmingCharacters(in: .whitespacesAndNewlines)
        if finalisedSoFar.isEmpty { return trimmedPartial }
        if trimmedPartial.isEmpty { return finalisedSoFar }
        return finalisedSoFar + " " + trimmedPartial
    }
}
