import UIKit
import PDFKit

struct ExportManager {

    // MARK: - PDF export

    static func generatePDF(record: TranscriptionRecord) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842) // A4
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        return renderer.pdfData { ctx in
            ctx.beginPage()
            let g = ctx.cgContext

            // UMR Blue header bar
            g.setFillColor(UIColor(red: 0, green: 0.247, blue: 0.498, alpha: 1).cgColor)
            g.fill(CGRect(x: 0, y: 0, width: 595, height: 70))

            // Header text
            let headerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 18, weight: .semibold),
                .foregroundColor: UIColor.white
            ]
            "UMR Transkription".draw(at: CGPoint(x: 40, y: 22), withAttributes: headerAttrs)

            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10, weight: .regular),
                .foregroundColor: UIColor.white.withAlphaComponent(0.7)
            ]
            "Universitätsmedizin Rostock · DSGVO-konform".draw(at: CGPoint(x: 40, y: 46), withAttributes: subAttrs)

            // Metadata block
            var y: CGFloat = 96
            let labelAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 9, weight: .semibold),
                .foregroundColor: UIColor.systemGray
            ]
            let valueAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 11),
                .foregroundColor: UIColor.black
            ]

            func drawMeta(_ label: String, _ value: String) {
                label.uppercased().draw(at: CGPoint(x: 40, y: y), withAttributes: labelAttrs)
                y += 14
                value.draw(at: CGPoint(x: 40, y: y), withAttributes: valueAttrs)
                y += 20
            }

            drawMeta("Datum", record.formattedDate)
            drawMeta("Dauer", record.formattedDuration)
            drawMeta("Sprache", record.language.uppercased())
            drawMeta("Modell", record.modelUsed)

            // Divider
            y += 4
            g.setStrokeColor(UIColor.systemGray4.cgColor)
            g.setLineWidth(0.5)
            g.move(to: CGPoint(x: 40, y: y))
            g.addLine(to: CGPoint(x: 555, y: y))
            g.strokePath()
            y += 16

            // Transcript label
            "TRANSKRIPT".draw(at: CGPoint(x: 40, y: y), withAttributes: labelAttrs)
            y += 18

            // Transcript text (wrapped)
            let transcriptAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12),
                .foregroundColor: UIColor.black
            ]
            let textRect = CGRect(x: 40, y: y, width: 515, height: 842 - y - 60)
            record.transcript.draw(in: textRect, withAttributes: transcriptAttrs)

            // Footer
            let footerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 8),
                .foregroundColor: UIColor.systemGray3
            ]
            let footer = "Erstellt mit UMR Transkription · Lokale KI · Audio wurde nicht übertragen"
            footer.draw(at: CGPoint(x: 40, y: 810), withAttributes: footerAttrs)
        }
    }

    // MARK: - Plain text for Notes / Share

    static func plainText(record: TranscriptionRecord) -> String {
        """
        UMR Transkription
        \(record.formattedDate) · \(record.formattedDuration) · \(record.language.uppercased())

        ---

        \(record.transcript)

        ---
        Erstellt mit UMR Transkription (Whisper \(record.modelUsed))
        """
    }

    // MARK: - Share sheet

    static func share(record: TranscriptionRecord, from view: UIView) {
        let pdfData = generatePDF(record: record)
        let pdfURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("UMR_Transkription_\(record.id).pdf")
        try? pdfData.write(to: pdfURL)

        let text = plainText(record: record)
        let items: [Any] = [text, pdfURL]

        let av = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            // iPad popover
            av.popoverPresentationController?.sourceView = view
            root.present(av, animated: true)
        }
    }
}
