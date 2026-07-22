import SwiftUI

struct ContentView: View {
    @StateObject private var ambientVM = AmbientViewModel()
    @StateObject private var store = TranscriptionStore()

    var body: some View {
        TabView {
            AmbientListeningView(vm: ambientVM, store: store)
                .tabItem {
                    Label("Hören", systemImage: "waveform.badge.mic")
                }

            HistoryView(store: store)
                .tabItem {
                    Label("Verlauf", systemImage: "list.bullet.rectangle")
                }
        }
        .tint(Color("MedventiBlue"))
        .task {
            await ambientVM.loadModels()
        }
    }
}
