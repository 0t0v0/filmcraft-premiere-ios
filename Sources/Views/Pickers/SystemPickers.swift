import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import AVFoundation

/// Native AVPlayerLayer host view (zero SwiftUI VideoPlayer chrome so it looks 100% like Premiere Pro's monitor canvas)
struct AVPlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    var videoGravity: AVLayerVideoGravity = .resizeAspect

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.backgroundColor = .clear
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.playerLayer.videoGravity = videoGravity
    }

    final class PlayerContainerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

/// Multi-select Photo Library Picker for Videos & Images.
/// Uses `.current` representation for instant native copy (no 20s transcode freeze) and streams progress callbacks.
struct MediaPhotosPicker: UIViewControllerRepresentable {
    var onStartLoading: ((Int) -> Void)? = nil
    let onPicked: ([URL]) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.selectionLimit = 10
        config.filter = .any(of: [.videos, .images])
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onStartLoading: onStartLoading, onPicked: onPicked, dismiss: dismiss)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onStartLoading: ((Int) -> Void)?
        let onPicked: ([URL]) -> Void
        let dismiss: DismissAction

        init(
            onStartLoading: ((Int) -> Void)?,
            onPicked: @escaping ([URL]) -> Void,
            dismiss: DismissAction
        ) {
            self.onStartLoading = onStartLoading
            self.onPicked = onPicked
            self.dismiss = dismiss
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            dismiss()
            guard !results.isEmpty else { return }

            DispatchQueue.main.async {
                self.onStartLoading?(results.count)
            }

            let group = DispatchGroup()
            var indexedURLs: [(Int, URL)] = []
            let lock = NSLock()

            for (idx, result) in results.enumerated() {
                let provider = result.itemProvider
                let candidateTypes: [String] = [
                    UTType.movie.identifier,
                    UTType.quickTimeMovie.identifier,
                    UTType.mpeg4Movie.identifier,
                    UTType.audiovisualContent.identifier,
                    UTType.image.identifier,
                    UTType.jpeg.identifier,
                    UTType.png.identifier,
                    UTType.heic.identifier
                ]
                let matchedType = candidateTypes.first { provider.hasItemConformingToTypeIdentifier($0) }
                    ?? provider.registeredTypeIdentifiers.first

                guard let chosenType = matchedType else { continue }
                group.enter()

                provider.loadFileRepresentation(forTypeIdentifier: chosenType) { tempURL, _ in
                    if let tempURL = tempURL {
                        let isImage = provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                            && !provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
                        let fallbackExt = isImage ? "jpg" : "mov"
                        let ext = tempURL.pathExtension.isEmpty ? fallbackExt : tempURL.pathExtension.lowercased()
                        let baseName = Self.safeBaseName(from: tempURL)
                        let copyURL = FileManager.default.temporaryDirectory
                            .appendingPathComponent("\(UUID().uuidString.prefix(8))_\(baseName).\(ext)")
                        if (try? FileManager.default.copyItem(at: tempURL, to: copyURL)) != nil {
                            lock.lock()
                            indexedURLs.append((idx, copyURL))
                            lock.unlock()
                        }
                        group.leave()
                    } else if provider.canLoadObject(ofClass: UIImage.self) {
                        provider.loadObject(ofClass: UIImage.self) { obj, _ in
                            defer { group.leave() }
                            if let img = obj as? UIImage, let data = img.jpegData(compressionQuality: 0.92) {
                                let copyURL = FileManager.default.temporaryDirectory
                                    .appendingPathComponent("\(UUID().uuidString.prefix(8))_Photo.jpg")
                                if (try? data.write(to: copyURL)) != nil {
                                    lock.lock()
                                    indexedURLs.append((idx, copyURL))
                                    lock.unlock()
                                }
                            }
                        }
                    } else {
                        group.leave()
                    }
                }
            }

            group.notify(queue: .main) {
                let ordered = indexedURLs.sorted { $0.0 < $1.0 }.map { $0.1 }
                self.onPicked(ordered)
            }
        }

        private static func safeBaseName(from url: URL) -> String {
            let raw = url.deletingPathExtension().lastPathComponent
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
            let filtered = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
            let str = String(filtered).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
            return str.isEmpty ? "Clip" : String(str.prefix(24))
        }
    }
}

/// iOS Files App Picker for Video, Audio, and Image assets
struct MediaDocumentPicker: UIViewControllerRepresentable {
    var onStartLoading: ((Int) -> Void)? = nil
    let onPicked: ([URL]) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let types: [UTType] = [.movie, .mpeg4Movie, .quickTimeMovie, .audio, .mp3, .wav, .mpeg4Audio, .image]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onStartLoading: onStartLoading, onPicked: onPicked, dismiss: dismiss)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onStartLoading: ((Int) -> Void)?
        let onPicked: ([URL]) -> Void
        let dismiss: DismissAction

        init(
            onStartLoading: ((Int) -> Void)?,
            onPicked: @escaping ([URL]) -> Void,
            dismiss: DismissAction
        ) {
            self.onStartLoading = onStartLoading
            self.onPicked = onPicked
            self.dismiss = dismiss
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            dismiss()
            guard !urls.isEmpty else { return }
            onStartLoading?(urls.count)
            onPicked(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            dismiss()
        }
    }
}

/// Native iOS Share Sheet for exporting/sharing rendered video files
struct ShareSheetView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
