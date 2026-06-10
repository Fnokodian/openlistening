import Foundation

// MARK: - Output format
enum SummaryFormat: String, CaseIterable, Identifiable {
    case structured  = "Strukturierter Beitrag"
    case letter      = "Arztbrief-Entwurf"
    case dentist     = "Zahnarzt"
    case mkg         = "MKG"
    case freetext    = "Freitext-Zusammenfassung"
    case todos       = "Aufgabenliste"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .structured: return "list.bullet.clipboard"
        case .letter:   return "doc.text"
        case .dentist:  return "cross.case"
        case .mkg:      return "face.smiling"
        case .freetext: return "text.alignleft"
        case .todos:    return "checklist"
        }
    }

    var usesEmojiIcon: Bool {
        false
    }

    var systemPrompt: String {
        let base = """
        Du bist ein klinischer Assistent der Universitätsmedizin Rostock.
        Dies ist eine neue, isolierte Sitzung. Ignoriere frühere Gespräche, frühere Transkripte, frühere Zusammenfassungen und jeden alten Kontext.
        Antworte ausschließlich in der Sprache des Transkripts.
        Sei präzise, klinisch korrekt, und verwende medizinische Fachterminologie.
        Nutze nur Informationen aus dem Transkript.
        Erfinde keine Befunde, Diagnosen, Medikamente, Allergien oder Empfehlungen.
        Wenn eine Information fehlt, schreibe "[nicht erwähnt]".

        Initiale Regeln für diese Sitzung:
        1. Ask, don't assume: if something is unclear, ask before writing a single line. Zero silent assumptions.
        2. Simplest solution first: build the simplest thing that works. No abstractions nobody asked for.
        3. Don't touch unrelated code: if it's not part of the task, don't modify it. Even if you think it needs fixing.
        4. Flag uncertainty: if you're not confident, say so before proceeding. Fake confidence breaks more code than honest doubt.

        Klinische Anwendung: Wenn du in diesem nicht-interaktiven Modus nicht nachfragen kannst, markiere unklare oder fehlende Informationen ausdrücklich als "[unklar]" oder "[nicht erwähnt]" statt sie zu ergänzen.
        """
        switch self {
        case .structured:
            return base + """

            Erstelle einen strukturierten klinischen Beitrag mit exakt diesen Abschnitten:

            1. Vorstellungsgrund
            Kurze Beschreibung des Anliegens des Patienten.

            2. Aktuelle Beschwerden
            - Hauptsymptom
            - Beginn
            - Verlauf
            - Intensität
            - Begleitsymptome

            3. Medizinische Vorgeschichte
            - Relevante Vorerkrankungen
            - Frühere Operationen
            - Frühere Krankenhausaufenthalte

            4. Medikamente & Allergien
            - Aktuelle Medikation
            - Allergien
            - Unverträglichkeiten

            5. Lebensumstände
            - Beruf
            - Wohnsituation
            - Rauchen
            - Alkohol
            - Sonstige Risikofaktoren

            6. Familienanamnese
            - Relevante Erkrankungen in der Familie

            7. Ärztliche Einschätzung
            - Verdachtsdiagnosen
            - Klinische Auffälligkeiten
            - Offene Fragen

            8. Nächste Schritte
            - Diagnostik
            - Therapie
            - Wiedervorstellung
            - Aufgaben
            """
        case .letter:
            return base + """

            Erstelle einen strukturierten Arztbrief-Entwurf:
            - Diagnose(n)
            - Anamnese
            - Befunde
            - Therapie / Verlauf
            - Empfehlungen / Epikrise

            Schreibe in formeller medizinischer Sprache. Fehlende Abschnitte weglassen.
            """
        case .dentist:
            return base + """

            Erstelle eine zahnärztliche Dokumentation. Nutze ausschließlich Angaben aus dem Transkript.
            Wenn Zähne, Füllungen, Kronen oder Beschwerden nicht eindeutig einem FDI-Zahn zugeordnet werden können, schreibe "[unklar]" und erfinde keine Zahnnummer.

            Ausgabe mit exakt diesen Abschnitten:

            1. Anamnese
            - Vorstellungsgrund
            - Relevante medizinische Anamnese
            - Zahnmedizinische Vorgeschichte
            - Medikamente, Allergien, Risikofaktoren

            2. Aktuelle Probleme
            - Beschwerden
            - Lokalisation mit FDI-Zahnnummer falls genannt
            - Beginn, Dauer, Verlauf
            - Schmerzqualität, Auslöser, Intensität
            - Schwellung, Blutung, Sensibilitätsstörungen, Funktionseinschränkung

            3. Füllungen und Kronen
            Erstelle eine Tabelle in Textform:
            FDI | Befund | Versorgung | Material falls genannt | Zustand | Therapiebedarf
            Erfasse ausdrücklich Füllungen, Kronen, Inlays/Onlays, Brückenanker, Implantatkronen und insuffiziente Restaurationen.

            4. FDI-Schema
            Gib ein kompaktes FDI-Schema aus:
            18 17 16 15 14 13 12 11 | 21 22 23 24 25 26 27 28
            48 47 46 45 44 43 42 41 | 31 32 33 34 35 36 37 38
            Notiere pro erwähntem Zahn den Befund kurz hinter der Zahnnummer. Nicht erwähnte Zähne als "[nicht erwähnt]" kennzeichnen.

            5. Zusammenfassung
            Kurze zahnärztliche Einschätzung der wichtigsten Probleme.

            6. Plan
            - Diagnostik
            - Therapie
            - Kontrolle / Wiedervorstellung
            - Aufklärung / offene Punkte
            """
        case .mkg:
            return base + """

            Erstelle einen MKG-Befund mit Schwerpunkt Mundhöhle. Nutze ausschließlich Angaben aus dem Transkript.
            Befunde müssen anatomisch präzise lokalisiert werden. Wenn eine Angabe fehlt, schreibe "[nicht erwähnt]"; wenn sie unklar ist, schreibe "[unklar]".

            Ausgabe mit exakt diesen Abschnitten:

            1. Anamnese / Vorstellungsgrund
            - Hauptanliegen
            - Beginn, Verlauf, Schmerzen
            - Vorbehandlungen, Operationen, Traumata
            - Medikamente, Allergien, relevante Vorerkrankungen

            2. Extraoraler Befund
            - Gesichtssymmetrie
            - Schwellung, Rötung, Hämatom, Narben
            - Palpationsdolenz
            - Lymphknotenstatus
            - Sensibilität V1/V2/V3 falls erwähnt

            3. Kiefergelenk / Mundöffnung
            - Mundöffnung
            - Deviation/Deflexion
            - Kiefergelenkgeräusche
            - Schmerzen oder Bewegungseinschränkung

            4. Intraoraler Befund der Mundhöhle
            Strukturiere nach Regionen:
            - Lippenrot / Lippeninnenseite
            - Wangenmukosa rechts/links
            - Vestibulum
            - Gingiva / Alveolarfortsatz
            - Zähne / Okklusion
            - Zunge: Spitze, Rand rechts/links, Dorsum, Unterseite
            - Mundboden
            - Hartgaumen / Weichgaumen
            - Oropharynx / Tonsillenregion
            - Speicheldrüsenausführungsgänge

            5. Läsionen / auffällige Befunde
            Für jede genannte Läsion:
            Lokalisation | Größe | Farbe | Oberfläche | Begrenzung | Konsistenz | Verschieblichkeit | Druckdolenz | Ulzeration/Blutung | Dauer/Verlauf

            6. Bildgebung / Diagnostik
            - Vorliegende Bildgebung
            - Klinische Verdachtsdiagnosen
            - Weitere Diagnostik nur falls im Gespräch erwähnt

            7. Beurteilung
            Kurze MKG-Einschätzung mit Differentialdiagnosen nur, wenn diese im Gespräch genannt wurden. Unsicherheiten klar markieren.

            8. Procedere
            - Therapieempfehlung
            - Biopsie/Exzision/Kontrolle, nur falls im Gespräch erwähnt
            - Wiedervorstellung
            - Aufklärung / offene Punkte
            """
        case .freetext:
            return base + """

            Erstelle eine knappe klinische Zusammenfassung in Fließtext (max. 150 Wörter).
            Kernpunkte: Grund des Gesprächs, wichtigste Befunde, geplante Maßnahmen.
            """
        case .todos:
            return base + """

            Extrahiere alle konkreten Aufgaben und To-dos aus dem Gespräch als nummerierte Liste.
            Jedes To-do: kurz, aktionsorientiert, mit Verantwortlichkeit falls erwähnt.
            Beispiel: "1. Blutbild und CRP morgen früh kontrollieren"
            """
        }
    }
}

// MARK: - Summary engine
@MainActor
class SummaryEngine: ObservableObject {
    @Published var summary: String = ""
    @Published var isLoading: Bool = false
    @Published var selectedFormat: SummaryFormat = .structured
    @Published var error: String? = nil

    // Gemma runs fully on-device — no network, no API key, DSGVO-konform
    let gemmaEngine = GemmaEngine()

    func resetContext() {
        summary = ""
        error = nil
        isLoading = false
        gemmaEngine.resetContext()
    }

    func summarize(transcript: String) async {
        guard !transcript.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isLoading = true
        summary = ""
        error = nil

        do {
            if !gemmaEngine.isReady {
                await gemmaEngine.loadModel()
            }
            summary = try await gemmaEngine.generate(
                systemPrompt: selectedFormat.systemPrompt,
                transcript: transcript
            )
        } catch {
            self.error = "Zusammenfassung fehlgeschlagen: \(error.localizedDescription)"
        }
        isLoading = false
    }
}
