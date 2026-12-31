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

/// Multi-select Photo Library Picker for Videos & Images
struct MediaPhotosPicker: UIViewControllerRepresentable {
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
        Coordinator(onPicked: onPicked, dismiss: dismiss)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPicked: ([URL]) -> Void
        let dismiss: DismissAction

        init(onPicked: @escaping ([URL]) -> Void, dismiss: DismissAction) {
            self.onPicked = onPicked
            self.dismiss = dismiss
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            dismiss()
            guard !results.isEmpty else { return }

            let group = DispatchGroup()
            var urls: [URL] = []
            let lock = NSLock()

            for result in results {
                let provider = result.itemProvider
                let typeID: String?
                if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                    typeID = UTType.movie.identifier
                } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    typeID = UTType.image.identifier
                } else {
                    typeID = nil
                }

                guard let chosenType = typeID else { continue }
                group.enter()
                provider.loadFileRepresentation(forTypeIdentifier: chosenType) { tempURL, _ in
                    defer { group.leave() }
                    guard let tempURL = tempURL else { return }
                    let ext = tempURL.pathExtension.isEmpty ? "mov" : tempURL.pathExtension
                    let copyURL = FileManager.default.temporaryDirectory
                        .appendingPathComponent("\(UUID().uuidString).\(ext)")
                    do {
                        try FileManager.default.copyItem(at: tempURL, to: copyURL)
                        lock.lock()
                        urls.append(copyURL)
                        lock.unlock()
                    } catch {
                        print("Temp copy failed: \(error)")
                    }
                }
            }

            group.notify(queue: .main) {
                self.onPicked(urls)
            }
        }
    }
}

/// iOS Files App Picker for Video, Audio, and Image assets
struct MediaDocumentPicker: UIViewControllerRepresentable {
    let onPicked: ([URL]) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let types: [UTType] = [.movie, .mpeg4Movie, .quickTimeMovie, .audio, .mp3, .wav, .mpeg4Audio, .image]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPicked: ([URL]) -> Void

        init(onPicked: @escaping ([URL]) -> Void) {
            self.onPicked = onPicked
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPicked(urls)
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
