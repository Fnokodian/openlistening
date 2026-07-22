import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: TranscriptionStore
    @State private var selectedRecord: TranscriptionRecord?
    @State private var shareProxy = ShareProxy()

    var body: some View {
        NavigationStack {
            Group {
                if store.records.isEmpty {
                    ContentUnavailableView(
                        "Kein Verlauf",
                        systemImage: "waveform.slash",
                        description: Text("Transkribierte Aufnahmen erscheinen hier.")
                    )
                } else {
                    List {
                        ForEach(store.records) { record in
                            Button {
                                selectedRecord = record
                            } label: {
                                RecordRow(record: record)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            store.delete(at: offsets)
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Verlauf")
            .sheet(item: $selectedRecord) { record in
                RecordDetailView(record: record, onShare: {
                    shareProxy.share(record: record)
                })
            }
        }
        .background(ShareProxyView(proxy: shareProxy))
    }
}

// MARK: - Row
struct RecordRow: View {
    let record: TranscriptionRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(record.formattedDate)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color("MedventiBlue"))
                Spacer()
                Text(record.formattedDuration)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
                Text(record.language.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color("MedventiBlue").opacity(0.8))
                    .cornerRadius(4)
            }
            Text(record.shortPreview)
                .font(.system(size: 14))
                .foregroundColor(.primary)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Detail
struct RecordDetailView: View {
    let record: TranscriptionRecord
    let onShare: () -> Void
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Metadata
                    HStack(spacing: 16) {
                        metaChip(icon: "calendar", text: record.formattedDate)
                        metaChip(icon: "timer", text: record.formattedDuration)
                        metaChip(icon: "globe", text: record.language.uppercased())
                    }
                    .padding(.horizontal, 16)

                    // Transcript
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Transkript", systemImage: "doc.text")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color("MedventiBlue"))
                            .padding(.horizontal, 16)

                        Text(record.transcript)
                            .font(.system(size: 17))
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground))
                    }

                    // Copy button
                    Button {
                        UIPasteboard.general.string = record.transcript
                    } label: {
                        Label("Text kopieren", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color(.secondarySystemGroupedBackground))
                            .cornerRadius(12)
                    }
                    .padding(.horizontal, 16)
                    .buttonStyle(.plain)
                    .foregroundColor(Color("MedventiBlue"))
                }
                .padding(.top, 16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Transkript")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Schließen") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        onShare()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .tint(Color("MedventiBlue"))
                }
            }
        }
    }

    func metaChip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10))
            Text(text)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundColor(Color("MedventiBlue"))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color("MedventiBlue").opacity(0.1))
        .cornerRadius(8)
    }
}
