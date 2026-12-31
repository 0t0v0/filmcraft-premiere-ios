import Foundation
import AVFoundation
import UIKit
import CoreGraphics

final class MediaManager {
    static let shared = MediaManager()

    private let fileManager = FileManager.default
    private let thumbnailCache = NSCache<NSString, UIImage>()
    private var waveformCache: [UUID: [Float]] = [:]

    private init() {
        createDirectoriesIfNeeded()
    }

    var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var mediaDirectory: URL {
        documentsDirectory.appendingPathComponent("FilmCraftMedia", isDirectory: true)
    }

    var projectsDirectory: URL {
        documentsDirectory.appendingPathComponent("FilmCraftProjects", isDirectory: true)
    }

    var exportsDirectory: URL {
        documentsDirectory.appendingPathComponent("FilmCraftExports", isDirectory: true)
    }

    private func createDirectoriesIfNeeded() {
        for dir in [mediaDirectory, projectsDirectory, exportsDirectory] {
            if !fileManager.fileExists(atPath: dir.path) {
                try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            }
        }
    }

    func fileURL(for relativePath: String) -> URL {
        mediaDirectory.appendingPathComponent(relativePath)
    }

    func projectFileURL() -> URL {
        projectsDirectory.appendingPathComponent("default_project.fcproj.json")
    }

    // MARK: - Import File into Sandbox
    func importMediaFile(from sourceURL: URL, preferredName: String? = nil) async throws -> MediaAssetItem {
        createDirectoriesIfNeeded()
        let ext = sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension.lowercased()
        let rawName = preferredName ?? sourceURL.deletingPathExtension().lastPathComponent
        let displayName = rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Clip" : rawName

        // ASCII-safe filename on disk while keeping original display name in UI
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let safeFileBase = String(displayName.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }.prefix(28))
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let finalBase = safeFileBase.isEmpty ? "Clip" : safeFileBase
        let uniqueFilename = "\(UUID().uuidString.prefix(8))_\(finalBase).\(ext)"
        let destURL = mediaDirectory.appendingPathComponent(uniqueFilename)

        let needsAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if needsAccess {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        if fileManager.fileExists(atPath: destURL.path) {
            try fileManager.removeItem(at: destURL)
        }

        // Fast move if source is already in our temp directory; otherwise copy cleanly
        if sourceURL.path.hasPrefix(fileManager.temporaryDirectory.path) {
            do {
                try fileManager.moveItem(at: sourceURL, to: destURL)
            } catch {
                try fileManager.copyItem(at: sourceURL, to: destURL)
            }
        } else {
            try fileManager.copyItem(at: sourceURL, to: destURL)
        }

        return try await inspectAsset(at: destURL, relativePath: uniqueFilename, displayName: displayName)
    }

    func inspectAsset(at url: URL, relativePath: String, displayName: String) async throws -> MediaAssetItem {
        let ext = url.pathExtension.lowercased()
        let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "webp", "tiff"]
        if imageExtensions.contains(ext) {
            let img = UIImage(contentsOfFile: url.path)
            let size = img?.size ?? CGSize(width: 1920, height: 1080)
            return MediaAssetItem(
                name: displayName,
                relativePath: relativePath,
                kind: .image,
                duration: 5.0,
                width: Double(size.width),
                height: Double(size.height),
                fps: 30.0,
                hasAudio: false,
                labelColor: .violet
            )
        }

        let asset = AVURLAsset(url: url)
        let durationTime = try await asset.load(.duration)
        let durationSeconds = max(0.1, CMTimeGetSeconds(durationTime).isFinite ? CMTimeGetSeconds(durationTime) : 5.0)

        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)

        if let vTrack = videoTracks.first {
            let naturalSize = try await vTrack.load(.naturalSize)
            let preferredTransform = try await vTrack.load(.preferredTransform)
            let transformed = naturalSize.applying(preferredTransform)
            let width = abs(transformed.width)
            let height = abs(transformed.height)
            let nominalFPS = try await vTrack.load(.nominalFrameRate)
            let fps = nominalFPS > 1 ? Double(nominalFPS) : 30.0

            return MediaAssetItem(
                name: displayName,
                relativePath: relativePath,
                kind: .video,
                duration: durationSeconds,
                width: width > 0 ? Double(width) : 1920,
                height: height > 0 ? Double(height) : 1080,
                fps: fps,
                hasAudio: !audioTracks.isEmpty,
                labelColor: .iris
            )
        } else {
            return MediaAssetItem(
                name: displayName,
                relativePath: relativePath,
                kind: .audio,
                duration: durationSeconds,
                width: 0,
                height: 0,
                fps: 30.0,
                hasAudio: true,
                labelColor: .caribbean
            )
        }
    }

    // MARK: - Generate SMPTE Color Bars Clip (Authentic Premiere Feature)
    func generateSMPTEColorBarsClip(duration: Double = 6.0, fps: Int32 = 30) async throws -> MediaAssetItem {
        createDirectoriesIfNeeded()
        let filename = "SMPTE_Bars_\(UUID().uuidString.prefix(6)).mp4"
        let outURL = mediaDirectory.appendingPathComponent(filename)
        if fileManager.fileExists(atPath: outURL.path) {
            try fileManager.removeItem(at: outURL)
        }

        let width = 1280
        let height = 720
        let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false

        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attrs)
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let totalFrames = Int(duration * Double(fps))
        let barsImage = renderSMPTEImage(size: CGSize(width: width, height: height))

        for frameIdx in 0..<totalFrames {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            if let pool = adaptor.pixelBufferPool,
               let pb = makePixelBuffer(from: barsImage, frameIndex: frameIdx, fps: Int(fps), pool: pool, width: width, height: height) {
                let time = CMTime(value: CMTimeValue(frameIdx), timescale: fps)
                adaptor.append(pb, withPresentationTime: time)
            }
        }

        input.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }

        return MediaAssetItem(
            name: "SMPTE HD Color Bars",
            relativePath: filename,
            kind: .video,
            duration: duration,
            width: Double(width),
            height: Double(height),
            fps: Double(fps),
            hasAudio: false,
            labelColor: .cerulean
        )
    }

    private func renderSMPTEImage(size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let w = size.width
            let h = size.height
            let topH = h * 0.67
            let midH = h * 0.08
            let botH = h * 0.25

            let topColors: [UIColor] = [
                UIColor(red: 0.75, green: 0.75, blue: 0.75, alpha: 1),
                UIColor(red: 0.75, green: 0.75, blue: 0.0, alpha: 1),
                UIColor(red: 0.0, green: 0.75, blue: 0.75, alpha: 1),
                UIColor(red: 0.0, green: 0.75, blue: 0.0, alpha: 1),
                UIColor(red: 0.75, green: 0.0, blue: 0.75, alpha: 1),
                UIColor(red: 0.75, green: 0.0, blue: 0.0, alpha: 1),
                UIColor(red: 0.0, green: 0.0, blue: 0.75, alpha: 1)
            ]
            let barW = w / CGFloat(topColors.count)
            for (idx, c) in topColors.enumerated() {
                c.setFill()
                ctx.fill(CGRect(x: CGFloat(idx) * barW, y: 0, width: barW + 1, height: topH))
            }

            let midColors: [UIColor] = [
                UIColor(red: 0.0, green: 0.0, blue: 0.75, alpha: 1),
                UIColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1),
                UIColor(red: 0.75, green: 0.0, blue: 0.75, alpha: 1),
                UIColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1),
                UIColor(red: 0.0, green: 0.75, blue: 0.75, alpha: 1),
                UIColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1),
                UIColor(red: 0.75, green: 0.75, blue: 0.75, alpha: 1)
            ]
            for (idx, c) in midColors.enumerated() {
                c.setFill()
                ctx.fill(CGRect(x: CGFloat(idx) * barW, y: topH, width: barW + 1, height: midH))
            }

            UIColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: topH + midH, width: w, height: botH))

            // Draw subtle Premiere / FilmCraft studio badge on bottom bar
            let badgeRect = CGRect(x: w * 0.34, y: topH + midH + botH * 0.25, width: w * 0.32, height: botH * 0.50)
            UIColor(red: 0.08, green: 0.08, blue: 0.12, alpha: 0.92).setFill()
            UIBezierPath(roundedRect: badgeRect, cornerRadius: 10).fill()

            let text = "FILMCRAFT PRO • HD 720p" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 22, weight: .bold),
                .foregroundColor: UIColor(red: 0.60, green: 0.60, blue: 1.0, alpha: 1.0)
            ]
            let tSize = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: badgeRect.midX - tSize.width / 2, y: badgeRect.midY - tSize.height / 2), withAttributes: attrs)
        }
    }

    private func makePixelBuffer(from image: UIImage, frameIndex: Int, fps: Int, pool: CVPixelBufferPool, width: Int, height: Int) -> CVPixelBuffer? {
        var pixelBufferOut: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBufferOut) == kCVReturnSuccess,
              let pb = pixelBufferOut else { return nil }

        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pb),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        if let cgImg = image.cgImage {
            ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: width, height: height))
        }

        // Animated timecode bar across bottom so playback visibly moves
        let progress = CGFloat(frameIndex % max(1, fps * 6)) / CGFloat(max(1, fps * 6))
        ctx.setFillColor(UIColor(red: 0.18, green: 0.55, blue: 0.92, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(width) * progress, height: 10))

        return pb
    }

    // MARK: - Thumbnail Generator
    func thumbnail(for item: MediaAssetItem, at timeSeconds: Double = 0.2) async -> UIImage? {
        let key = "\(item.id.uuidString)_\(Int((timeSeconds * 10).rounded()))" as NSString
        if let cached = thumbnailCache.object(forKey: key) {
            return cached
        }

        let url = fileURL(for: item.relativePath)
        if item.kind == .image {
            if let img = UIImage(contentsOfFile: url.path) {
                thumbnailCache.setObject(img, forKey: key)
                return img
            }
            return nil
        }
        guard item.kind == .video else { return nil }

        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 240, height: 140)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

        let cmTime = CMTime(seconds: max(0, min(timeSeconds, max(0, item.duration - 0.05))), preferredTimescale: 600)
        return await withCheckedContinuation { continuation in
            generator.generateCGImageAsynchronously(for: cmTime) { cgImg, _, _ in
                if let cgImg = cgImg {
                    let uiImage = UIImage(cgImage: cgImg)
                    self.thumbnailCache.setObject(uiImage, forKey: key)
                    continuation.resume(returning: uiImage)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - Audio Waveform Extractor
    func waveformSamples(for item: MediaAssetItem, targetCount: Int = 80) async -> [Float] {
        if let cached = waveformCache[item.id] {
            return cached
        }
        let url = fileURL(for: item.relativePath)
        let asset = AVURLAsset(url: url)

        guard let audioTrack = (try? await asset.loadTracks(withMediaType: .audio))?.first else {
            return []
        }

        do {
            let reader = try AVAssetReader(asset: asset)
            let outputSettings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatLinearPCM),
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
            let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: outputSettings)
            reader.add(output)
            reader.startReading()

            var rawPeaks: [Float] = []
            while let sampleBuffer = output.copyNextSampleBuffer(),
                  let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) {
                let length = CMBlockBufferGetDataLength(blockBuffer)
                var data = Data(count: length)
                data.withUnsafeMutableBytes { ptr in
                    if let baseAddress = ptr.baseAddress {
                        _ = CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: length, destination: baseAddress)
                    }
                }
                let sampleCount = length / MemoryLayout<Int16>.size
                data.withUnsafeBytes { rawBuf in
                    let samples = rawBuf.bindMemory(to: Int16.self)
                    let strideStep = max(1, sampleCount / 32)
                    var idx = 0
                    while idx < sampleCount {
                        let norm = abs(Float(samples[idx])) / Float(Int16.max)
                        rawPeaks.append(norm)
                        idx += strideStep
                    }
                }
            }

            guard !rawPeaks.isEmpty else { return [] }
            var downsampled = [Float](repeating: 0, count: targetCount)
            let binSize = max(1, rawPeaks.count / targetCount)
            for i in 0..<targetCount {
                let start = i * binSize
                let end = min(rawPeaks.count, start + binSize)
                if start < end {
                    let peak = rawPeaks[start..<end].max() ?? 0
                    downsampled[i] = min(1.0, max(0.06, peak))
                }
            }
            waveformCache[item.id] = downsampled
            return downsampled
        } catch {
            return []
        }
    }

    // MARK: - Project Save / Load
    func saveProject(_ project: FilmCraftProject) {
        createDirectoriesIfNeeded()
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            let data = try encoder.encode(project)
            try data.write(to: projectFileURL(), options: .atomic)
        } catch {
            print("Failed to save project: \(error)")
        }
    }

    func loadProject() -> FilmCraftProject? {
        let url = projectFileURL()
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(FilmCraftProject.self, from: data)
        } catch {
            return nil
        }
    }
}
