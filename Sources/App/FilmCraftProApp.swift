import SwiftUI
import AVFoundation
import UIKit

final class PremiereAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        return .landscape
    }
}

@main
struct FilmCraftProApp: App {
    @UIApplicationDelegateAdaptor(PremiereAppDelegate.self) private var appDelegate
    @StateObject private var store = EditorStore()

    init() {
        configureAudioSession()
    }

    var body: some Scene {
        WindowGroup {
            MainWorkbenchView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
                .onAppear {
                    forceLandscapeOrientation()
                }
        }
    }

    private func forceLandscapeOrientation() {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        let preferences = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: .landscape)
        windowScene.requestGeometryUpdate(preferences) { _ in }
        windowScene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers])
        try? session.setActive(true)
    }
}
