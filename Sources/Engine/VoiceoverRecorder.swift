import Foundation
import AVFoundation

@MainActor
final class VoiceoverRecorder: NSObject, ObservableObject {
    @Published var isRecording: Bool = false
    @Published var elapsedSeconds: Double = 0.0
    @Published var inputLevel: Float = 0.0

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var currentURL: URL?

    func startRecording() -> Bool {
        let filename = "Voiceover_\(Int(Date().timeIntervalSince1970)).m4a"
        let url = MediaManager.shared.mediaDirectory.appendingPathComponent(filename)

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        do {
            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.isMeteringEnabled = true
            rec.record()
            self.recorder = rec
            self.currentURL = url
            self.isRecording = true
            self.elapsedSeconds = 0.0

            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self = self, let r = self.recorder, r.isRecording else { return }
                    r.updateMeters()
                    let db = r.averagePower(forChannel: 0)
                    self.inputLevel = max(0, min(1, (db + 54.0) / 54.0))
                    self.elapsedSeconds = r.currentTime
                }
            }
            return true
        } catch {
            print("Voiceover record error: \(error)")
            return false
        }
    }

    func stopRecording() -> URL? {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
        inputLevel = 0.0
        let url = currentURL
        currentURL = nil
        return url
    }
}
