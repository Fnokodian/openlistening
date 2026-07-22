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

                    MedventiHeader()

                    // ── Language + format pickers ─────────────
                    PickerCard(vm: vm, summaryEngine: vm.summaryEngine)

                    // ── Central listen button ─────────────────
                    ListenButton(vm: vm)

                    // ── Live transcript (Apple Speech only) ───
                    if vm.state == .listening && !vm.liveText.isEmpty {
                        LiveTranscriptCard(text: vm.liveText)
                    }

                    // ── Processing states ─────────────────────
                    if vm.state == .transcribing {
                        StatusCard(icon: "waveform", text: "Transkribiere mit Whisper…", color: Color("MedventiBlue"))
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

                    Text("build 0.1.0726 · Apache 2.0 licensed")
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

// MARK: - Medventi Header
struct MedventiHeader: View {
    var body: some View {
        Text("open listening")
            .font(.system(size: 32, weight: .semibold, design: .serif))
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
                        .foregroundColor(Color("MedventiBlue"))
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
    @ObservedObject var summaryEngine: SummaryEngine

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
                .tint(Color("MedventiBlue"))
                .frame(minWidth: 190, alignment: .trailing)
            }

            Divider()

            // Output format
            VStack(alignment: .leading, spacing: 10) {
                Label("Ausgabe", systemImage: "doc.badge.gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)

                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8)
                ], spacing: 8) {
                    ForEach(SummaryFormat.allCases) { format in
                        OutputFormatButton(
                            format: format,
                            isSelected: summaryEngine.selectedFormat == format
                        ) {
                            let previous = summaryEngine.selectedFormat
                            withAnimation(.easeInOut(duration: 0.16)) {
                                summaryEngine.selectedFormat = format
                            }
                            // Switching format after a completed session
                            // means: start a new recording in that format.
                            // The old session is already saved to history.
                            if previous != format {
                                vm.startFreshSessionIfDone()
                            }
                        }
                    }
                }
            }

            // Gemma download hint
            if !summaryEngine.gemmaEngine.isModelDownloaded {
                GemmaDownloadBanner(engine: summaryEngine.gemmaEngine)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
        .disabled(vm.state == .listening || vm.state == .transcribing || vm.state == .summarizing)
    }
}

struct OutputFormatButton: View {
    let format: SummaryFormat
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: format.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 18)

                Text(format.rawValue)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 0)
            }
            .foregroundColor(isSelected ? .white : Color("MedventiBlue"))
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(isSelected ? Color("MedventiBlue") : Color("MedventiBlue").opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color("MedventiBlue").opacity(isSelected ? 0 : 0.22), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(format.rawValue)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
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
                            .fill(isListening ? Color.red : Color("MedventiAccent"))
                            .frame(width: 90, height: 90)
                            .shadow(color: (isListening ? Color.red : Color("MedventiAccent")).opacity(0.35),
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
                .font(.system(size: 16))
                .foregroundColor(.primary)
                .lineSpacing(4)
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
                        .foregroundColor(Color("MedventiBlue"))
                    } else {
                        Label(format.rawValue, systemImage: format.icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color("MedventiBlue"))
                    }
                    Spacer()
                    Button {
                        UIPasteboard.general.string = summary
                    } label: {
                        Text("Kopieren")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color("MedventiBlue"))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color("MedventiBlue").opacity(0.1))
                            .cornerRadius(6)
                    }
                }

                if summary.isEmpty {
                    Text("Keine Zusammenfassung verfügbar (API offline)")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                        .italic()
                } else {
                    // Graphical tooth schema (dental format only), fed by the
                    // machine-readable "FDI-BEFUNDE:" line the model emits.
                    if format == .dentist {
                        ToothSchemaView(findings: dentalFindings)
                    }

                    Text(displayedSummary)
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
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
                    .lineSpacing(4)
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
            .foregroundColor(Color("MedventiBlue"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }

    // MARK: Dental parsing

    /// True if the line is the machine-readable FDI line — tolerant of
    /// markdown decoration the model sometimes adds ("**FDI-BEFUNDE:**").
    private func isFdiLine(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "*", with: "")
            .trimmingCharacters(in: .whitespaces)
            .uppercased()
            .hasPrefix("FDI-BEFUNDE")
    }

    /// Normalises a spoken tooth token to an FDI code: "14", "1.4", "2,3"
    /// all yield the two-digit code. Returns nil for anything invalid.
    private func fdiCode(from token: String) -> Int? {
        let digits = token.filter(\.isNumber)
        guard digits.count == 2, let tooth = Int(digits) else { return nil }
        let quadrant = tooth / 10, position = tooth % 10
        guard (1...4).contains(quadrant), (1...8).contains(position) else { return nil }
        return tooth
    }

    /// Findings parsed from the machine-readable first line, e.g.
    /// "FDI-BEFUNDE: 42=Krone (Gold); 46=Krone (Keramik)".
    private var dentalFindings: [Int: String] {
        guard let line = summary
            .components(separatedBy: .newlines)
            .first(where: { isFdiLine($0) })
        else { return [:] }

        guard let colon = line.firstIndex(of: ":") else { return [:] }
        let payload = line[line.index(after: colon)...]
            .replacingOccurrences(of: "*", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard !payload.isEmpty, payload.lowercased() != "keine" else { return [:] }

        var result: [Int: String] = [:]
        for entry in payload.components(separatedBy: ";") {
            let parts = entry.components(separatedBy: "=")
            guard parts.count == 2, let tooth = fdiCode(from: parts[0]) else { continue }
            var finding = parts[1].trimmingCharacters(in: .whitespaces)
            if finding.hasSuffix(".") { finding = String(finding.dropLast()) }
            if !finding.isEmpty { result[tooth] = finding }
        }
        return result
    }

    /// Summary text without the machine-readable FDI line.
    private var displayedSummary: String {
        summary
            .components(separatedBy: .newlines)
            .filter { !isFdiLine($0) }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Tooth Schema View
//
// Compact FDI chart: two rows of 16 (upper 18-28, lower 48-38), quadrant gap
// in the middle. Teeth with findings are highlighted; findings are listed
// below as chips.
struct ToothSchemaView: View {
    let findings: [Int: String]

    private let upperRow = [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28]
    private let lowerRow = [48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Zahnschema (FDI)", systemImage: "square.grid.4x3.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.secondary)

            VStack(spacing: 4) {
                toothRow(upperRow)
                toothRow(lowerRow)
            }

            if !findings.isEmpty {
                FlowLayoutCompat(spacing: 6) {
                    ForEach(findings.sorted(by: { $0.key < $1.key }), id: \.key) { tooth, finding in
                        Text("\(tooth) \(finding)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Color("MedventiBlue"))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color("MedventiBlue").opacity(0.1))
                            .cornerRadius(6)
                    }
                }

                // Copyable Unicode version of the schema incl. findings —
                // pastes cleanly into KIS/PVS free-text fields.
                Text(unicodeSchema)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    UIPasteboard.general.string = unicodeSchema
                } label: {
                    Label("Schema kopieren", systemImage: "doc.on.doc")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color("MedventiBlue"))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color("MedventiBlue").opacity(0.05))
        .cornerRadius(10)
    }

    /// Plain-text FDI schema with ° marking teeth that carry a finding,
    /// followed by one line per finding. Monospaced-friendly.
    private var unicodeSchema: String {
        func row(_ teeth: [Int]) -> String {
            teeth.enumerated().map { index, tooth in
                let cell = findings[tooth] != nil ? "\(tooth)°" : "\(tooth) "
                return (index == 8 ? "│ " : "") + cell
            }.joined(separator: " ")
        }
        var lines = [row(upperRow), row(lowerRow)]
        if !findings.isEmpty {
            lines.append("")
            for (tooth, finding) in findings.sorted(by: { $0.key < $1.key }) {
                lines.append("\(tooth)° \(finding)")
            }
        }
        return lines.joined(separator: "\n")
    }

    private func toothRow(_ teeth: [Int]) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(teeth.enumerated()), id: \.element) { index, tooth in
                if index == 8 {
                    // Midline between quadrants
                    Rectangle()
                        .fill(Color.secondary.opacity(0.4))
                        .frame(width: 1, height: 18)
                        .padding(.horizontal, 1)
                }
                toothCell(tooth)
            }
        }
    }

    private func toothCell(_ tooth: Int) -> some View {
        let hasFinding = findings[tooth] != nil
        return Text("\(tooth)")
            .font(.system(size: 9, weight: hasFinding ? .bold : .regular, design: .monospaced))
            .foregroundColor(hasFinding ? .white : .secondary)
            .frame(maxWidth: .infinity, minHeight: 20)
            .background(hasFinding ? Color("MedventiBlue") : Color(.tertiarySystemFill))
            .cornerRadius(4)
            .accessibilityLabel(hasFinding ? "Zahn \(tooth): \(findings[tooth] ?? "")" : "Zahn \(tooth)")
    }
}

/// Minimal wrapping layout for the finding chips (iOS 16+).
struct FlowLayoutCompat: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Local Model Banner
struct GemmaDownloadBanner: View {
    @ObservedObject var engine: GemmaEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if engine.isDownloading {
                HStack(spacing: 10) {
                    ProgressView(value: engine.downloadProgress)
                        .tint(Color("MedventiBlue"))
                    Text("\(Int(engine.downloadProgress * 100)) %")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
                Text("Lokales Apple-Modell wird vorbereitet …")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Lokales Apple-Modell nicht bereit")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.primary)
                        Text("Danach kann die Strukturierung auf unterstützten Geräten lokal laufen")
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
                    .background(Color("MedventiBlue"))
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
        .background(Color("MedventiBlue").opacity(0.07))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color("MedventiBlue").opacity(0.2)))
        .cornerRadius(10)
    }
}
