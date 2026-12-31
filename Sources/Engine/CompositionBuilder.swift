import Foundation
import AVFoundation
import CoreGraphics

struct BuiltComposition {
    let composition: AVMutableComposition
    let videoComposition: AVMutableVideoComposition
    let audioMix: AVMutableAudioMix
    let totalDuration: Double
}

final class CompositionBuilder {
    static func build(
        project: FilmCraftProject,
        renderSizeOverride: CGSize? = nil,
        fpsOverride: Double? = nil
    ) -> BuiltComposition {
        let sequence = project.sequence
        let renderSize = renderSizeOverride ?? CGSize(width: sequence.width, height: sequence.height)
        let fps = fpsOverride ?? sequence.fps
        let timescale: CMTimeScale = 600

        let composition = AVMutableComposition()
        let assetsByID = Dictionary(uniqueKeysWithValues: project.mediaAssets.map { ($0.id, $0) })
        let tracksByID = Dictionary(uniqueKeysWithValues: sequence.tracks.map { ($0.id, $0) })

        let anyAudioSolo = sequence.tracks.contains { $0.kind == .audio && $0.isSolo }

        // Map each video clip to its own composition video track + preferredTransform
        var clipTrackIDs: [UUID: CMPersistentTrackID] = [:]
        var clipTransforms: [UUID: CGAffineTransform] = [:]
        var clipImageURLs: [UUID: URL] = [:]
        var audioMixParams: [AVMutableAudioMixInputParameters] = []

        // Order video tracks bottom-to-top (V1 -> V2 -> V3)
        let videoTrackOrder = sequence.tracks
            .filter { $0.kind == .video }
            .sorted { $0.index < $1.index }

        for track in videoTrackOrder {
            guard track.isVisible else { continue }
            let trackClips = sequence.clips
                .filter { $0.trackID == track.id && $0.isEnabled }
                .sorted { $0.startTime < $1.startTime }

            for clip in trackClips {
                if clip.kind == .graphic { continue }
                guard let assetID = clip.mediaAssetID, let mediaItem = assetsByID[assetID] else { continue }
                let fileURL = MediaManager.shared.fileURL(for: mediaItem.relativePath)

                if clip.kind == .image {
                    clipImageURLs[clip.id] = fileURL
                    clipTrackIDs[clip.id] = kCMPersistentTrackID_Invalid
                    continue
                }

                let avAsset = AVURLAsset(url: fileURL)
                let srcDuration = max(0.05, clip.sourceDurationUsed)
                let assetDur = CMTimeGetSeconds(avAsset.duration)
                let safeSourceStart = max(0, min(clip.sourceStart, max(0, assetDur - 0.05)))
                let safeSourceDur = min(srcDuration, max(0.05, assetDur - safeSourceStart))
                let sourceRange = CMTimeRange(
                    start: CMTime(seconds: safeSourceStart, preferredTimescale: timescale),
                    duration: CMTime(seconds: safeSourceDur, preferredTimescale: timescale)
                )
                let insertAt = CMTime(seconds: max(0, clip.startTime), preferredTimescale: timescale)
                let targetDuration = CMTime(seconds: max(0.05, clip.duration), preferredTimescale: timescale)

                if let srcVideoTrack = avAsset.tracks(withMediaType: .video).first,
                   let compVideoTrack = composition.addMutableTrack(
                    withMediaType: .video,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                   ) {
                    do {
                        try compVideoTrack.insertTimeRange(sourceRange, of: srcVideoTrack, at: insertAt)
                        if abs(clip.speed - 1.0) > 0.01 {
                            let insertedRange = CMTimeRange(start: insertAt, duration: sourceRange.duration)
                            compVideoTrack.scaleTimeRange(insertedRange, toDuration: targetDuration)
                        }
                        clipTrackIDs[clip.id] = compVideoTrack.trackID
                        clipTransforms[clip.id] = srcVideoTrack.preferredTransform
                    } catch {
                        print("Video insert error: \(error)")
                    }
                }

                // Embedded audio from video clips (if not muted)
                if mediaItem.hasAudio, !clip.isMuted,
                   let srcAudioTrack = avAsset.tracks(withMediaType: .audio).first,
                   let compAudioTrack = composition.addMutableTrack(
                    withMediaType: .audio,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                   ) {
                    let a1Track = sequence.tracks.first { $0.kind == .audio && $0.index == 1 }
                    let effectiveMuted = (a1Track?.isMuted ?? false) || (anyAudioSolo && !(a1Track?.isSolo ?? false))
                    if !effectiveMuted {
                        do {
                            try compAudioTrack.insertTimeRange(sourceRange, of: srcAudioTrack, at: insertAt)
                            if abs(clip.speed - 1.0) > 0.01 {
                                let insertedRange = CMTimeRange(start: insertAt, duration: sourceRange.duration)
                                compAudioTrack.scaleTimeRange(insertedRange, toDuration: targetDuration)
                            }
                            let params = AVMutableAudioMixInputParameters(track: compAudioTrack)
                            let trackLinear = dbToLinear(a1Track?.volumeDB ?? 0.0)
                            let gain = Float(max(0, min(2.0, clip.volume * trackLinear)))
                            params.setVolume(gain, at: insertAt)
                            audioMixParams.append(params)
                        } catch {
                            print("Embedded audio insert error: \(error)")
                        }
                    }
                }
            }
        }

        // Dedicated Audio tracks (A1, A2, A3)
        let audioTracks = sequence.tracks.filter { $0.kind == .audio }
        for track in audioTracks {
            let effectiveMuted = track.isMuted || (anyAudioSolo && !track.isSolo)
            guard !effectiveMuted else { continue }

            let trackClips = sequence.clips
                .filter { $0.trackID == track.id && $0.isEnabled && !$0.isMuted }
                .sorted { $0.startTime < $1.startTime }

            for clip in trackClips {
                guard let assetID = clip.mediaAssetID, let mediaItem = assetsByID[assetID] else { continue }
                let fileURL = MediaManager.shared.fileURL(for: mediaItem.relativePath)
                let avAsset = AVURLAsset(url: fileURL)
                guard let srcAudioTrack = avAsset.tracks(withMediaType: .audio).first,
                      let compAudioTrack = composition.addMutableTrack(
                        withMediaType: .audio,
                        preferredTrackID: kCMPersistentTrackID_Invalid
                      ) else { continue }

                let assetDur = CMTimeGetSeconds(avAsset.duration)
                let safeStart = max(0, min(clip.sourceStart, max(0, assetDur - 0.05)))
                let safeDur = min(max(0.05, clip.sourceDurationUsed), max(0.05, assetDur - safeStart))
                let sourceRange = CMTimeRange(
                    start: CMTime(seconds: safeStart, preferredTimescale: timescale),
                    duration: CMTime(seconds: safeDur, preferredTimescale: timescale)
                )
                let insertAt = CMTime(seconds: max(0, clip.startTime), preferredTimescale: timescale)
                let targetDuration = CMTime(seconds: max(0.05, clip.duration), preferredTimescale: timescale)

                do {
                    try compAudioTrack.insertTimeRange(sourceRange, of: srcAudioTrack, at: insertAt)
                    if abs(clip.speed - 1.0) > 0.01 {
                        let insertedRange = CMTimeRange(start: insertAt, duration: sourceRange.duration)
                        compAudioTrack.scaleTimeRange(insertedRange, toDuration: targetDuration)
                    }
                    let params = AVMutableAudioMixInputParameters(track: compAudioTrack)
                    let trackLinear = dbToLinear(track.volumeDB)
                    let gain = Float(max(0, min(2.0, clip.volume * trackLinear)))
                    params.setVolume(gain, at: insertAt)
                    audioMixParams.append(params)
                } catch {
                    print("Audio track insert error: \(error)")
                }
            }
        }

        // Build non-overlapping time slices for custom PremiereVideoCompositor instructions
        let totalDuration = max(0.1, sequence.clips.map { $0.endTime }.max() ?? 1.0)
        var boundaries: Set<Int64> = [0, Int64((totalDuration * Double(timescale)).rounded())]

        let visibleVideoClips = sequence.clips.filter { clip in
            guard clip.isEnabled else { return false }
            guard let t = tracksByID[clip.trackID], t.kind == .video, t.isVisible else { return false }
            return true
        }

        for clip in visibleVideoClips {
            let s = Int64((max(0, clip.startTime) * Double(timescale)).rounded())
            let e = Int64((max(0.01, clip.endTime) * Double(timescale)).rounded())
            boundaries.insert(s)
            boundaries.insert(e)
        }

        let sortedBounds = boundaries.sorted()
        var instructions: [AVVideoCompositionInstructionProtocol] = []

        for i in 0..<(max(0, sortedBounds.count - 1)) {
            let startVal = sortedBounds[i]
            let endVal = sortedBounds[i + 1]
            guard endVal > startVal else { continue }

            let midSec = Double(startVal + endVal) / (2.0 * Double(timescale))
            let range = CMTimeRange(
                start: CMTime(value: startVal, timescale: timescale),
                duration: CMTime(value: endVal - startVal, timescale: timescale)
            )

            var activeLayers: [PremiereLayerSpec] = []
            var activeGraphics: [PremiereGraphicOverlaySpec] = []

            for track in videoTrackOrder where track.isVisible {
                let matching = visibleVideoClips.filter {
                    $0.trackID == track.id && midSec >= $0.startTime && midSec < $0.endTime
                }
                for clip in matching {
                    if clip.kind == .graphic, let graphicStyle = clip.graphic {
                        activeGraphics.append(
                            PremiereGraphicOverlaySpec(
                                clipStartTime: clip.startTime,
                                clipDuration: clip.duration,
                                motion: clip.motion,
                                graphic: graphicStyle,
                                transitionIn: clip.transitionIn,
                                transitionInDuration: clip.transitionInDuration,
                                transitionOut: clip.transitionOut,
                                transitionOutDuration: clip.transitionOutDuration
                            )
                        )
                    } else if let trackID = clipTrackIDs[clip.id] {
                        activeLayers.append(
                            PremiereLayerSpec(
                                trackID: trackID,
                                preferredTransform: clipTransforms[clip.id] ?? .identity,
                                clipStartTime: clip.startTime,
                                clipDuration: clip.duration,
                                motion: clip.motion,
                                lumetri: clip.lumetri,
                                transitionIn: clip.transitionIn,
                                transitionInDuration: clip.transitionInDuration,
                                transitionOut: clip.transitionOut,
                                transitionOutDuration: clip.transitionOutDuration,
                                imageURL: clipImageURLs[clip.id]
                            )
                        )
                    }
                }
            }

            let instruction = PremiereCompositionInstruction(
                timeRange: range,
                layers: activeLayers,
                graphics: activeGraphics,
                renderSize: renderSize
            )
            instructions.append(instruction)
        }

        // Ensure composition always has at least one instruction for valid videoComposition
        if instructions.isEmpty {
            let fallbackRange = CMTimeRange(start: .zero, duration: CMTime(seconds: totalDuration, preferredTimescale: timescale))
            instructions.append(
                PremiereCompositionInstruction(
                    timeRange: fallbackRange,
                    layers: [],
                    graphics: [],
                    renderSize: renderSize
                )
            )
        }

        let videoComposition = AVMutableVideoComposition()
        videoComposition.customVideoCompositorClass = PremiereVideoCompositor.self
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(1, Int32(fps.rounded()))))
        videoComposition.instructions = instructions

        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = audioMixParams

        return BuiltComposition(
            composition: composition,
            videoComposition: videoComposition,
            audioMix: audioMix,
            totalDuration: totalDuration
        )
    }

    private static func dbToLinear(_ db: Double) -> Double {
        if db <= -47.5 { return 0.0 }
        return pow(10.0, db / 20.0)
    }
}
