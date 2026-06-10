import SwiftUI

struct AmbientListeningView: View {
    @ObservedObject var vm: AmbientViewModel
    @ObservedObject var store: TranscriptionStore
    @State private var shareProxy = ShareProxy()
    @State private var autoSavedRecordID: UUID?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {

                    UMRHeader()

                    // ── Language + format pickers ─────────────
                    PickerCard(vm: vm)

                    // ── Central listen button ─────────────────
                    ListenButton(vm: vm)

                    // ── Live transcript (Apple Speech only) ───
                    if vm.state == .listening && !vm.liveText.isEmpty {
                        LiveTranscriptCard(text: vm.liveText)
                    }

                    // ── Processing states ─────────────────────
                    if vm.state == .transcribing {
                        StatusCard(icon: "waveform", text: "Transkribiere mit Whisper…", color: Color("UMRBlue"))
                    }
                    if vm.state == .summarizing {
                        StatusCard(icon: "brain", text: "Erstelle \(vm.summaryEngine.selectedFormat.rawValue)…", color: .purple)
                    }

                    // ── Final transcript ──────────────────────
                    if vm.state == .done && !vm.finalTranscript.isEmpty {
                        TranscriptResultCard(
                            transcript: vm.finalTranscript,
                            summary: vm.summaryEngine.summary,
                            format: vm.summaryEngine.selectedFormat,
                            onSave: { saveToStore() },
                            onShare: { record in shareProxy.share(record: record) },
                            onNew: { vm.reset() }
                        )
                    }

                    // ── Error ─────────────────────────────────
                    if case .error(let msg) = vm.state {
                        ErrorCard(message: msg)
                    }

                    Spacer(minLength: 24)

                    Text("build 0.1 · Apache 2.0 licensed")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.bottom, 8)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
            }
            .background(Color(.systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
        }
        .background(ShareProxyView(proxy: shareProxy))
        .onChange(of: vm.state) { _, newState in
            handleAutoSave(for: newState)
        }
    }

    private func saveToStore() {
        saveOrUpdateTranscriptRecord()
    }

    private func handleAutoSave(for state: AmbientState) {
        switch state {
        case .listening:
            autoSavedRecordID = nil
        case .summarizing, .done:
            saveOrUpdateTranscriptRecord()
        default:
            break
        }
    }

    private func saveOrUpdateTranscriptRecord() {
        guard !vm.finalTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let combinedTranscript = vm.finalTranscript + (vm.summaryEngine.summary.isEmpty ? "" : "\n\n──\n\n" + vm.summaryEngine.summary)
        if let id = autoSavedRecordID {
            store.update(id: id) { record in
                record.language = vm.selectedLanguage
                record.transcript = combinedTranscript
                record.modelUsed = vm.engineLabel
                record.sessionID = vm.currentSessionID
                record.segmentsFileName = vm.currentSegmentsFileName
                record.transcriptFileName = vm.currentTranscriptFileName
            }
        } else {
            let record = TranscriptionRecord(
                duration: 0,
                language: vm.selectedLanguage,
                transcript: combinedTranscript,
                modelUsed: vm.engineLabel,
                sessionID: vm.currentSessionID,
                segmentsFileName: vm.currentSegmentsFileName,
                transcriptFileName: vm.currentTranscriptFileName
            )
            autoSavedRecordID = record.id
            store.add(record)
        }
    }
}

// MARK: - UMR Header
struct UMRHeader: View {
    var body: some View {
        Text("ambient listening")
            .font(.custom("Poppins-Bold", size: 28))
            .fontWeight(.heavy)
            .foregroundColor(.black)
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityAddTraits(.isHeader)
            .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Engine Status Card
struct EngineStatusCard: View {
    @ObservedObject var vm: AmbientViewModel

    var statusColor: Color {
        switch vm.state {
        case .ready, .done: return .green
        case .listening: return .red
        case .loadingModel, .transcribing, .summarizing: return .orange
        case .error: return .red
        case .idle: return .gray
        }
    }

    var statusText: String {
        switch vm.state {
        case .idle: return "Initialisiere…"
        case .loadingModel: return "Lade Modelle…"
        case .ready: return "Bereit"
        case .listening: return "Hört zu…"
        case .transcribing: return "Transkribiert…"
        case .summarizing: return "Zusammenfassung…"
        case .done: return ""
        case .error: return "Fehler"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Circle().fill(statusColor).frame(width: 8, height: 8)
                    Text(vm.engineLabel)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color("UMRBlue"))
                }
                if !statusText.isEmpty {
                    Text(statusText)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }
}

// MARK: - Picker Card
struct PickerCard: View {
    @ObservedObject var vm: AmbientViewModel

    var body: some View {
        VStack(spacing: 12) {
            // Language
            HStack {
                Label("Sprache", systemImage: "globe")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                Spacer()
                Picker("", selection: $vm.selectedLanguage) {
                    ForEach(vm.supportedLanguages, id: \.code) { lang in
                        Text(lang.name).tag(lang.code)
                    }
                }
                .pickerStyle(.menu)
                .tint(Color("UMRBlue"))
                .frame(minWidth: 190, alignment: .trailing)
            }

            Divider()

            // Output format
            HStack {
                Label("Ausgabe", systemImage: "doc.badge.gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                Spacer()
                Picker("", selection: $vm.summaryEngine.selectedFormat) {
                    ForEach(SummaryFormat.allCases) { fmt in
                        if fmt.usesEmojiIcon {
                            Text("\(fmt.icon) \(fmt.rawValue)").tag(fmt)
                        } else {
                            Label(fmt.rawValue, systemImage: fmt.icon).tag(fmt)
                        }
                    }
                }
                .pickerStyle(.menu)
                .tint(Color("UMRBlue"))
            }

            // Gemma download hint
            if !vm.summaryEngine.gemmaEngine.isModelDownloaded {
                GemmaDownloadBanner(engine: vm.summaryEngine.gemmaEngine)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
        .disabled(vm.state == .listening || vm.state == .transcribing || vm.state == .summarizing)
    }
}

// MARK: - Listen Button
struct ListenButton: View {
    @ObservedObject var vm: AmbientViewModel

    private var isListening: Bool { vm.state == .listening }
    private var isWorking: Bool {
        vm.state == .transcribing || vm.state == .summarizing || vm.state == .loadingModel
    }

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                // Outer pulse ring (when listening)
                if isListening {
                    Circle()
                        .stroke(Color.red.opacity(0.2), lineWidth: 2)
                        .frame(width: 110, height: 110)
                        .scaleEffect(1 + CGFloat(vm.audioLevel) * 0.15)
                        .animation(.spring(response: 0.15), value: vm.audioLevel)
                }

                Button {
                    Task {
                        if isListening {
                            await vm.stopListening()
                        } else if vm.state == .ready || vm.state == .done {
                            await vm.startListening()
                        }
                    }
	                } label: {
                    ZStack {
                        Circle()
                            .fill(isListening ? Color.red : Color("UMRRed"))
                            .frame(width: 90, height: 90)
                            .shadow(color: (isListening ? Color.red : Color("UMRRed")).opacity(0.35),
                                    radius: 16, y: 6)

                        if isWorking {
                            ProgressView().tint(.white).scaleEffect(1.2)
                        } else if isListening {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 26))
                                .foregroundColor(.white)
                        } else {
                            Image(systemName: "waveform.badge.mic")
                                .font(.system(size: 26))
                                .foregroundColor(.white)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(isWorking || vm.state == .idle || vm.state == .loadingModel)
            }

            Text(isListening ? "Tippen zum Stoppen – App hört mit" :
                 isWorking   ? "Verarbeite…" :
                 vm.state == .done ? "Neue Sitzung starten" :
                               "Tippen zum Starten")
                .font(.system(size: 13))
                .foregroundColor(isListening ? .red : .secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(16)
    }
}

// MARK: - Live Transcript Card
struct LiveTranscriptCard: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Live-Transkription", systemImage: "mic.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.red)
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(.primary)
                .lineSpacing(3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.05))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.red.opacity(0.2)))
        .cornerRadius(10)
    }
}

// MARK: - Status Card
struct StatusCard: View {
    let icon: String; let text: String; let color: Color
    var body: some View {
        HStack(spacing: 10) {
            ProgressView().tint(color)
            Image(systemName: icon).foregroundColor(color)
            Text(text).font(.system(size: 13)).foregroundColor(color)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.07))
        .cornerRadius(10)
    }
}

// MARK: - Error Card
struct ErrorCard: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.red)
            Text(message)
                .font(.system(size: 13))
                .foregroundColor(.red)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.07))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.red.opacity(0.2)))
        .cornerRadius(10)
    }
}

// MARK: - Transcript Result Card
struct TranscriptResultCard: View {
    let transcript: String
    let summary: String
    let format: SummaryFormat
    let onSave: () -> Void
    let onShare: (TranscriptionRecord) -> Void
    let onNew: () -> Void

    @State private var showTranscript = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            // Summary section
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    if format.usesEmojiIcon {
                        HStack(spacing: 6) {
                            Text(format.icon)
                            Text(format.rawValue)
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color("UMRBlue"))
                    } else {
                        Label(format.rawValue, systemImage: format.icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color("UMRBlue"))
                    }
                    Spacer()
                    Button {
                        UIPasteboard.general.string = summary
                    } label: {
                        Text("Kopieren")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color("UMRBlue"))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color("UMRBlue").opacity(0.1))
                            .cornerRadius(6)
                    }
                }

                if summary.isEmpty {
                    Text("Keine Zusammenfassung verfügbar (API offline)")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .italic()
                } else {
                    Text(summary)
                        .font(.system(size: 14))
                        .lineSpacing(4)
                        .foregroundColor(.primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)

            Divider().padding(.horizontal, 16)

            // Collapsible raw transcript
            Button {
                withAnimation(.spring(response: 0.3)) { showTranscript.toggle() }
            } label: {
                HStack {
                    Label("Rohtranskript", systemImage: "doc.text")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                    Spacer()
                    Image(systemName: showTranscript ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .padding(16)
            }
            .buttonStyle(.plain)

            if showTranscript {
                Text(transcript)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
            }

            Divider()

            // Action row
            HStack(spacing: 0) {
                actionBtn(icon: "square.and.arrow.up", label: "Exportieren") {
                    let rec = TranscriptionRecord(
                        language: "de",
                        transcript: transcript + "\n\n──\n\n" + summary,
                        modelUsed: "Apple Speech + Gemma"
                    )
                    onShare(rec)
                }
                Divider().frame(height: 44)
                actionBtn(icon: "square.and.arrow.down", label: "Speichern", action: onSave)
                Divider().frame(height: 44)
                actionBtn(icon: "arrow.counterclockwise", label: "Neu", action: onNew)
            }
        }
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    func actionBtn(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 15))
                Text(label).font(.system(size: 11))
            }
            .foregroundColor(Color("UMRBlue"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Gemma Download Banner
struct GemmaDownloadBanner: View {
    @ObservedObject var engine: GemmaEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if engine.isDownloading {
                HStack(spacing: 10) {
                    ProgressView(value: engine.downloadProgress)
                        .tint(Color("UMRBlue"))
                    Text("\(Int(engine.downloadProgress * 100)) %")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
                Text("Gemma 2B wird geladen (~1,3 GB) …")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Gemma-Modell nicht vorhanden")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.primary)
                        Text("Einmalig ~1,3 GB, danach vollständig offline")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Laden") {
                        Task { await engine.downloadModel() }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color("UMRBlue"))
                    .cornerRadius(8)
                }
                if let err = engine.error {
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundColor(.red)
                }
            }
        }
        .padding(12)
        .background(Color("UMRBlue").opacity(0.07))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color("UMRBlue").opacity(0.2)))
        .cornerRadius(10)
    }
}
