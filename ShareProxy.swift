import SwiftUI
import UIKit

// MARK: - Share Proxy
// Bridges the SwiftUI share sheet for TranscriptionRecords.
// Used via @State in parent views; ShareProxyView observes it via @ObservedObject.

final class ShareProxy: ObservableObject {
    @Published var record: TranscriptionRecord? = nil

    func share(record: TranscriptionRecord) {
        self.record = record
    }
}

// MARK: - Share Proxy View
// Attach as .background(ShareProxyView(proxy: shareProxy)) in the host view.
struct ShareProxyView: View {
    @ObservedObject var proxy: ShareProxy

    var body: some View {
        Color.clear
            .sheet(item: $proxy.record) { rec in
                let pdf = ExportManager.generatePDF(record: rec)
                ShareSheet(activityItems: [rec.transcript, pdf])
            }
    }
}

// MARK: - UIActivityViewController wrapper
struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
