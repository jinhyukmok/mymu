import SwiftUI

@main
struct MyMuApp: App {
    @StateObject private var audioManager = AudioManager.shared
    @StateObject private var libraryManager = LibraryManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(audioManager)
                .environmentObject(libraryManager)
                .preferredColorScheme(.dark)
        }
    }
}
