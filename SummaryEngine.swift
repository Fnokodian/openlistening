import Foundation

// MARK: - Output format
enum SummaryFormat: String, CaseIterable, Identifiable {
    case structured  = "Zusammenfassung"
    case visite      = "Visite"
    case letter      = "Arztbrief"
    case dentist     = "Dentaler Befund"
    case mkg         = "MKG-Befund"
    case freetext    = "Freitext"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .structured: return "list.bullet.clipboard"
        case .visite:   return "stethoscope"
        case .letter:   return "envelope"
        case .dentist:  return "cross.case"
        case .mkg:      return "face.smiling"
        case .freetext: return "text.alignleft"
        }
    }

    var usesEmojiIcon: Bool {
        false
    }

    var systemPrompt: String {
        let base = """
        Du bist ein klinischer Dokumentationsassistent.
        Dies ist eine neue, isolierte Sitzung. Ignoriere frühere Gespräche, frühere Transkripte, frühere Zusammenfassungen und jeden alten Kontext.
        Antworte ausschließlich in der Sprache des Transkripts.
        Sei präzise, klinisch korrekt, und verwende medizinische Fachterminologie.
        Nutze nur Informationen aus dem Transkript.
        Erfinde keine Befunde, Diagnosen, Medikamente, Allergien oder Empfehlungen.
        Wenn eine Information fehlt, schreibe "[nicht erwähnt]".
        Wenn eine Angabe unklar oder mehrdeutig ist, schreibe "[unklar]" statt sie zu ergänzen oder zu interpretieren.
        Formatiere die Ausgabe als reinen Text: keine Markdown-Zeichen, keine Sternchen, keine Rauten, keine Tabellen mit senkrechten Strichen.
        """
        switch self {
        case .structured:
            return base + """

            Erstelle einen strukturierten klinischen Beitrag mit exakt diesen Abschnitten.
            Wenn ein Punkt im Gespräch nicht angesprochen wurde, schreibe "nicht erhoben" — niemals "Keine bekannten" (nicht gefragt ist nicht dasselbe wie verneint).
            Gib KEINE eigenen Therapieempfehlungen. Nenne bei Therapie und nächsten Schritten nur, was im Gespräch tatsächlich besprochen wurde.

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

            8. ICD-10-Vorschläge
            Zu jeder Verdachtsdiagnose ein passender ICD-10-GM-Code, ausdrücklich als Vorschlag markiert.
            Format: "J20.9 Akute Bronchitis, nicht näher bezeichnet (Vorschlag — ärztlich zu prüfen)"

            9. Nächste Schritte
            Nur im Gespräch besprochene Diagnostik, Therapie, Wiedervorstellung und Aufgaben. Wurde nichts besprochen: "nicht erhoben".
            """
        case .visite:
            return base + """

            Erstelle einen kompakten Visitenbefund als Fließtext, wie er in einer Patientenkurve dokumentiert wird.

            Prüfe das Transkript in dieser Reihenfolge auf Angaben (Modul-Checkliste):
            1. Allgemeinzustand: AZ, Bewusstsein (wach/somnolent/soporös/komatös), Orientierung, Kooperation, Wohlbefinden, Schlaf, Übelkeit, Schwindel
            2. Vitalparameter / Infektstatus: Temperatur (afebril/febril), Blutdruck, Herzfrequenz, SpO2, Blutzucker, Infektzeichen, Antibiotikatherapie
            3. Schmerzen: NRS 0-10, Lokalisation, Ruhe-/Belastungsschmerz, Verlauf, Analgesie ausreichend/nicht ausreichend, Bedarfsmedikation
            4. Kardiorespiratorisch: Atmung (eupnoisch/dyspnoisch, Auskultation, Sauerstoffgabe), Kreislauf (stabil/instabil, normoton/normokard), Ödeme
            5. Neurologisch: nur falls erwähnt (GCS, Pupillen, Motorik, Sensibilität, neue Defizite)
            6. Wunde / Operationsgebiet: reizlos/gereizt/infiziert, Nachblutung, Sekretion, Schwellung, Dehiszenz, Verband. Bei MKG zusätzlich: Mundöffnung, intraorale Verhältnisse, Nahtverhältnisse, Okklusion, Sensibilität N. mentalis/infraorbitalis, Atemweg
            7. Abdomen / Ausscheidung: nur falls erwähnt (Abdomen, Darmgeräusche, Stuhlgang, Miktion, Drainagen, Katheter, Fördermengen)
            8. Ernährung / Kostaufbau: Kostform, vertragen/nicht vertragen, Trinkmenge
            9. Mobilisation: selbstständig / mit Unterstützung / bettlägerig, Physiotherapie, Thromboseprophylaxe
            10. Labor / Diagnostik: nur klinisch relevante Ergebnisse mit Bewertung (stabil/auffällig/steigend/fallend)
            11. Medikation: nur heute besprochene Änderungen, An- oder Absetzungen

            Regeln für die Ausgabe:
            - Ein zusammenhängender Absatz, beginnend mit "Visite: ". Telegrammstil-Fließtext wie im klinischen Alltag.
            - Erwähne NUR Module, zu denen im Transkript tatsächlich etwas gesagt wurde. Lasse alle anderen kommentarlos weg — keine "[nicht erwähnt]"-Einschübe im Visitentext.
            - Subjektive Angaben des Patienten (Schlaf, Befinden, Beschwerden, Hilfebedarf) gehören ausdrücklich in den Befund.
            - ERFINDE NICHTS: kein Alter, kein Geschlecht, keine Werte, keine Befunde, die nicht wörtlich im Transkript vorkommen. Jede Angabe in deiner Ausgabe muss sich auf eine Stelle im Transkript zurückführen lassen.
            - Schreibe Negativbefunde (z. B. "keine Nachblutung") nur, wenn sie ausdrücklich gesagt wurden. Nicht dokumentiert ist nicht dasselbe wie nicht vorhanden.
            - Komprimiere Gesprächssprache in klinische Kurzform: aus "der Operateur hat berichtet, dass alles gut gelaufen ist" wird "OP gut verlaufen"; aus "die Schwestern helfen beim Aufstehen" wird "Mobilisation mit Unterstützung durch Pflege".
            - Übernimm Verlaufsangaben, falls genannt: neu / zunehmend / unverändert / rückläufig / regredient.

            Danach, nur falls Maßnahmen besprochen wurden:
            Procedere:
            - eine Zeile pro Aufgabe

            Aufbau-Muster (nur Struktur, keine Inhalte — alle Inhalte kommen aus dem Transkript):
            Visite: <Vigilanz/Orientierung falls gesagt>. <subjektive Angaben des Patienten>. <objektive Befunde>. <OP-/Krankheitsverlauf falls gesagt>. <Medikation falls gesagt>.
            Procedere:
            - <besprochene Maßnahme>
            """
        case .letter:
            return base + """

            Erstelle einen strukturierten Arztbrief:
            - Diagnose(n)
            - Anamnese
            - Befunde
            - Therapie / Verlauf
            - Empfehlungen / Epikrise

            Schreibe in formeller medizinischer Sprache. Fehlende Abschnitte weglassen.
            """
        case .dentist:
            return base + """

            Erstelle einen zahnärztlichen Kurzbefund. Nutze nur Angaben aus dem Transkript.

            Das Transkript stammt aus Spracherkennung. Korrigiere typische Hörfehler:
            - Zahnnummern IMMER zweistellig ausgeben: "1.4", "2,3", "zwei drei" werden zu 14 bzw. 23. Niemals Punkt oder Komma in einer Zahnnummer. Vierstellige Zahlen sind zwei verschmolzene Zähne: "1817" = 18 und 17.
            - "Missio", "Miso" oder "mesio" = mesial. "Teil referiert" oder "teilreferiert" = teilretiniert. "sonderbar" oder "sondiert" = sondierbar. "Bleeding und Drawing" oder "Bleeding on Drawing" = Bleeding on Probing (BOP). "fehlt" oder "nicht da" nach einer Zahnnummer = Zahn fehlt.
            - Brücke "von X bis Y": X und Y sind Brückenanker, alle Zähne dazwischen (auch über die Mittellinie) Brückenglieder. Fehlt der zweite Anker im Transkript, schreibe "Endpfeiler [unklar]" und erfinde keine Zähne.

            Die Ausgabe besteht aus GENAU zwei Teilen, sonst nichts. Keine Sternchen, kein Fettdruck, keine weiteren Abschnitte.

            Zeile 1 (maschinenlesbar, nur Zähne mit Befund oder Versorgung):
            FDI-BEFUNDE: 14=Inlay (Keramik); 24=Karies okklusal
            Ohne solche Zähne: FDI-BEFUNDE: keine

            Danach:
            FDI-Schema
            Eine Zeile pro erwähntem Zahn in Diktierreihenfolge, Format "14: Inlay (Keramik)". Auch "unauffällig" und "intakt" übernehmen.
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
