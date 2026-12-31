import SwiftUI
import AVFoundation

@main
struct FilmCraftProApp: App {
    @StateObject private var store = EditorStore()

    init() {
        configureAudioSession()
    }

    var body: some Scene {
        WindowGroup {
            MainWorkbenchView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .statusBarHidden(false)
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers])
        try? session.setActive(true)
    }
}
