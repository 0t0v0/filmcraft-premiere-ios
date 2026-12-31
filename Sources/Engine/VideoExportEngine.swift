import Foundation
import AVFoundation
import Photos

@MainActor
final class VideoExportEngine: ObservableObject {
    @Published var isExporting: Bool = false
    @Published var progress: Double = 0.0
    @Published var statusMessage: String = ""
    @Published var exportedFileURL: URL? = nil
    @Published var errorMessage: String? = nil
    @Published var savedToPhotosSuccess: Bool = false

    private var exportSession: AVAssetExportSession?
    private var progressTimer: Timer?

    func export(
        project: FilmCraftProject,
        fileName: String,
        preset: ExportFormatPreset,
        container: ExportContainerFormat,
        fps: Double
    ) {
        guard !isExporting else { return }
        guard !project.sequence.clips.isEmpty else {
            errorMessage = "التايملاين فارغ. أضف مقطعاً واحداً على الأقل قبل التصدير."
            return
        }

        isExporting = true
        progress = 0.0
        errorMessage = nil
        exportedFileURL = nil
        savedToPhotosSuccess = false
        statusMessage = "جاري تجهيز التسلسل ومعالج الرسوميات..."

        let built = CompositionBuilder.build(
            project: project,
            renderSizeOverride: preset.resolution,
            fpsOverride: fps
        )

        let exportPresetName: String
        switch container {
        case .movHEVC:
            exportPresetName = AVAssetExportPresetHEVCHighestQuality
        case .mp4H264, .movQuickTime:
            exportPresetName = AVAssetExportPresetHighestQuality
        }

        guard let session = AVAssetExportSession(asset: built.composition, presetName: exportPresetName) else {
            isExporting = false
            errorMessage = "تعذر تهيئة محرك التصدير على هذا الجهاز."
            return
        }

        let safeBaseName = fileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "FilmCraft_Export"
            : fileName.replacingOccurrences(of: "/", with: "_")
        let stamp = Int(Date().timeIntervalSince1970)
        let outURL = MediaManager.shared.exportsDirectory
            .appendingPathComponent("\(safeBaseName)_\(stamp).\(container.fileExtension)")

        if FileManager.default.fileExists(atPath: outURL.path) {
            try? FileManager.default.removeItem(at: outURL)
        }

        session.outputURL = outURL
        session.outputFileType = (container == .mp4H264) ? .mp4 : .mov
        session.shouldOptimizeForNetworkUse = true
        session.videoComposition = built.videoComposition
        session.audioMix = built.audioMix

        self.exportSession = session
        statusMessage = "جاري التصدير بدقة \(Int(preset.resolution.width))×\(Int(preset.resolution.height)) • \(Int(fps)) إطار..."

        progressTimer?.invalidate()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, let s = self.exportSession else { return }
                self.progress = Double(s.progress)
            }
        }

        session.exportAsynchronously { [weak self] in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.progressTimer?.invalidate()
                self.progressTimer = nil
                self.isExporting = false

                switch session.status {
                case .completed:
                    self.progress = 1.0
                    self.exportedFileURL = outURL
                    self.statusMessage = "اكتمل التصدير بنجاح!"
                case .cancelled:
                    self.statusMessage = "تم إلغاء التصدير."
                default:
                    self.errorMessage = session.error?.localizedDescription ?? "حدث خطأ غير معروف أثناء التصدير."
                    self.statusMessage = "فشل التصدير."
                }
            }
        }
    }

    func cancelExport() {
        exportSession?.cancelExport()
        progressTimer?.invalidate()
        progressTimer = nil
        isExporting = false
        statusMessage = "تم الإلغاء"
    }

    func saveToPhotoLibrary() {
        guard let url = exportedFileURL else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    self.errorMessage = "يرجى السماح بالوصول إلى الصور من إعدادات الآيفون."
                }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { success, err in
                Task { @MainActor in
                    if success {
                        self.savedToPhotosSuccess = true
                        self.statusMessage = "تم الحفظ في ألبوم صور الآيفون!"
                    } else {
                        self.errorMessage = err?.localizedDescription ?? "تعذر حفظ الفيديو في الصور."
                    }
                }
            }
        }
    }
}
