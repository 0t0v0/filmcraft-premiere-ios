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
    /// Writes a tiny 0.5s silent WAV file once to ensure AVMutableComposition always has exact
    /// timeline duration even when the timeline contains only photos, titles, or gaps between videos.
    private static func silentAnchorURL() -> URL? {
        let url = MediaManager.shared.mediaDirectory.appendingPathComponent("_filmcraft_silent_anchor.wav")
        if FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        let sampleRate: UInt32 = 44100
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let numSamples: UInt32 = sampleRate / 2 // 0.5s
        let dataSize: UInt32 = numSamples * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let chunkSize: UInt32 = 36 + dataSize
        let byteRate: UInt32 = sampleRate * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign: UInt16 = numChannels * (bitsPerSample / 8)

        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        withUnsafeBytes(of: chunkSize.littleEndian) { data.append(contentsOf: $0) }
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        withUnsafeBytes(of: UInt32(16).littleEndian) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: UInt16(1).littleEndian) { data.append(contentsOf: $0) } // PCM
        withUnsafeBytes(of: numChannels.littleEndian) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: sampleRate.littleEndian) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: byteRate.littleEndian) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: blockAlign.littleEndian) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: bitsPerSample.littleEndian) { data.append(contentsOf: $0) }
        data.append(contentsOf: "data".utf8)
        withUnsafeBytes(of: dataSize.littleEndian) { data.append(contentsOf: $0) }
        data.append(Data(count: Int(dataSize)))

        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private struct VideoLanePool {
        var tracks: [(track: AVMutableCompositionTrack, busyUntil: Double)] = []

        mutating func allocateTrack(
            in composition: AVMutableComposition,
            startingAt start: Double,
            endingAt end: Double
        ) -> AVMutableCompositionTrack? {
            for i in tracks.indices {
                // Reuse existing track if previous clip ended at or before this clip starts
                if tracks[i].busyUntil <= start + 0.002 {
                    tracks[i].busyUntil = end
                    return tracks[i].track
                }
            }
            guard let newTrack = composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
            ) else { return nil }
            tracks.append((track: newTrack, busyUntil: end))
            return newTrack
        }
    }

    private struct AudioLanePool {
        var tracks: [(track: AVMutableCompositionTrack, busyUntil: Double)] = []

        mutating func allocateTrack(
            in composition: AVMutableComposition,
            startingAt start: Double,
            endingAt end: Double
        ) -> AVMutableCompositionTrack? {
            for i in tracks.indices {
                if tracks[i].busyUntil <= start + 0.002 {
                    tracks[i].busyUntil = end
                    return tracks[i].track
                }
            }
            guard let newTrack = composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            ) else { return nil }
            tracks.append((track: newTrack, busyUntil: end))
            return newTrack
        }
    }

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

        // Map each clip to its allocated composition video track + preferredTransform + actual inserted end time
        var clipTrackIDs: [UUID: CMPersistentTrackID] = [:]
        var clipTransforms: [UUID: CGAffineTransform] = [:]
        var clipImageURLs: [UUID: URL] = [:]
        var clipActualRanges: [UUID: (start: Double, end: Double)] = [:]

        // Audio mix parameters grouped per composition audio track so multiple clips on one track work cleanly
        var audioParamsByTrackID: [CMPersistentTrackID: AVMutableAudioMixInputParameters] = [:]

        // Order video tracks bottom-to-top (V1 -> V2 -> V3)
        let videoTrackOrder = sequence.tracks
            .filter { $0.kind == .video }
            .sorted { $0.index < $1.index }

        var videoPool = VideoLanePool()
        var audioPool = AudioLanePool()

        for track in videoTrackOrder {
            guard track.isVisible else { continue }
            let trackClips = sequence.clips
                .filter { $0.trackID == track.id && $0.isEnabled }
                .sorted { $0.startTime < $1.startTime }

            for clip in trackClips {
                if clip.kind == .graphic {
                    clipActualRanges[clip.id] = (clip.startTime, clip.endTime)
                    continue
                }
                guard let assetID = clip.mediaAssetID, let mediaItem = assetsByID[assetID] else { continue }
                let fileURL = MediaManager.shared.fileURL(for: mediaItem.relativePath)
                guard FileManager.default.fileExists(atPath: fileURL.path) else { continue }

                if clip.kind == .image {
                    clipImageURLs[clip.id] = fileURL
                    clipTrackIDs[clip.id] = kCMPersistentTrackID_Invalid
                    clipActualRanges[clip.id] = (clip.startTime, clip.endTime)
                    continue
                }

                let avAsset = AVURLAsset(url: fileURL)
                let assetDur = CMTimeGetSeconds(avAsset.duration)
                guard assetDur.isFinite && assetDur > 0.04 else { continue }

                let safeSourceStart = max(0, min(clip.sourceStart, max(0, assetDur - 0.04)))
                let requestedSourceDur = max(0.04, clip.duration * max(0.25, clip.speed))
                let safeSourceDur = min(requestedSourceDur, max(0.04, assetDur - safeSourceStart))
                let effectiveTimelineDur = safeSourceDur / max(0.25, clip.speed)

                let sourceRange = CMTimeRange(
                    start: CMTime(seconds: safeSourceStart, preferredTimescale: timescale),
                    duration: CMTime(seconds: safeSourceDur, preferredTimescale: timescale)
                )
                let insertAt = CMTime(seconds: max(0, clip.startTime), preferredTimescale: timescale)
                let targetDuration = CMTime(seconds: max(0.04, effectiveTimelineDur), preferredTimescale: timescale)

                if let srcVideoTrack = avAsset.tracks(withMediaType: .video).first,
                   let compVideoTrack = videoPool.allocateTrack(
                    in: composition,
                    startingAt: clip.startTime,
                    endingAt: clip.startTime + effectiveTimelineDur
                   ) {
                    do {
                        try compVideoTrack.insertTimeRange(sourceRange, of: srcVideoTrack, at: insertAt)
                        if abs(clip.speed - 1.0) > 0.01 {
                            let insertedRange = CMTimeRange(start: insertAt, duration: sourceRange.duration)
                            compVideoTrack.scaleTimeRange(insertedRange, toDuration: targetDuration)
                        }
                        clipTrackIDs[clip.id] = compVideoTrack.trackID
                        clipTransforms[clip.id] = srcVideoTrack.preferredTransform
                        clipActualRanges[clip.id] = (clip.startTime, clip.startTime + effectiveTimelineDur)
                    } catch {
                        print("Video insert error: \(error)")
                    }
                }

                // Embedded audio from video clips (if not muted)
                if mediaItem.hasAudio, !clip.isMuted,
                   let srcAudioTrack = avAsset.tracks(withMediaType: .audio).first {
                    let a1Track = sequence.tracks.first { $0.kind == .audio && $0.index == 1 }
                    let effectiveMuted = (a1Track?.isMuted ?? false) || (anyAudioSolo && !(a1Track?.isSolo ?? false))
                    if !effectiveMuted,
                       let compAudioTrack = audioPool.allocateTrack(
                        in: composition,
                        startingAt: clip.startTime,
                        endingAt: clip.startTime + effectiveTimelineDur
                       ) {
                        do {
                            try compAudioTrack.insertTimeRange(sourceRange, of: srcAudioTrack, at: insertAt)
                            if abs(clip.speed - 1.0) > 0.01 {
                                let insertedRange = CMTimeRange(start: insertAt, duration: sourceRange.duration)
                                compAudioTrack.scaleTimeRange(insertedRange, toDuration: targetDuration)
                            }
                            let params = audioParamsByTrackID[compAudioTrack.trackID]
                                ?? AVMutableAudioMixInputParameters(track: compAudioTrack)
                            let trackLinear = dbToLinear(a1Track?.volumeDB ?? 0.0)
                            applyAudioKeyframes(
                                clip: clip,
                                trackLinear: trackLinear,
                                effectiveDuration: effectiveTimelineDur,
                                timescale: timescale,
                                params: params
                            )
                            audioParamsByTrackID[compAudioTrack.trackID] = params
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
                guard FileManager.default.fileExists(atPath: fileURL.path) else { continue }
                let avAsset = AVURLAsset(url: fileURL)
                let assetDur = CMTimeGetSeconds(avAsset.duration)
                guard assetDur.isFinite && assetDur > 0.04,
                      let srcAudioTrack = avAsset.tracks(withMediaType: .audio).first else { continue }

                let safeStart = max(0, min(clip.sourceStart, max(0, assetDur - 0.04)))
                let reqDur = max(0.04, clip.duration * max(0.25, clip.speed))
                let safeDur = min(reqDur, max(0.04, assetDur - safeStart))
                let effectiveDur = safeDur / max(0.25, clip.speed)

                guard let compAudioTrack = audioPool.allocateTrack(
                    in: composition,
                    startingAt: clip.startTime,
                    endingAt: clip.startTime + effectiveDur
                ) else { continue }

                let sourceRange = CMTimeRange(
                    start: CMTime(seconds: safeStart, preferredTimescale: timescale),
                    duration: CMTime(seconds: safeDur, preferredTimescale: timescale)
                )
                let insertAt = CMTime(seconds: max(0, clip.startTime), preferredTimescale: timescale)
                let targetDuration = CMTime(seconds: max(0.04, effectiveDur), preferredTimescale: timescale)

                do {
                    try compAudioTrack.insertTimeRange(sourceRange, of: srcAudioTrack, at: insertAt)
                    if abs(clip.speed - 1.0) > 0.01 {
                        let insertedRange = CMTimeRange(start: insertAt, duration: sourceRange.duration)
                        compAudioTrack.scaleTimeRange(insertedRange, toDuration: targetDuration)
                    }
                    let params = audioParamsByTrackID[compAudioTrack.trackID]
                        ?? AVMutableAudioMixInputParameters(track: compAudioTrack)
                    let trackLinear = dbToLinear(track.volumeDB)
                    applyAudioKeyframes(
                        clip: clip,
                        trackLinear: trackLinear,
                        effectiveDuration: effectiveDur,
                        timescale: timescale,
                        params: params
                    )
                    audioParamsByTrackID[compAudioTrack.trackID] = params
                } catch {
                    print("Audio track insert error: \(error)")
                }
            }
        }

        // Desired total timeline duration
        let totalDuration = max(0.1, sequence.actualDuration)

        // Ensure composition duration always spans the full timeline (crucial for photo-only, graphic-only, or trailing gaps)
        let currentCompDur = CMTimeGetSeconds(composition.duration)
        if !currentCompDur.isFinite || currentCompDur < totalDuration - 0.02 {
            if let anchorURL = silentAnchorURL() {
                let anchorAsset = AVURLAsset(url: anchorURL)
                if let srcAudio = anchorAsset.tracks(withMediaType: .audio).first,
                   let anchorTrack = composition.addMutableTrack(
                    withMediaType: .audio,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                   ) {
                    let srcDur = min(CMTime(seconds: 0.4, preferredTimescale: timescale), anchorAsset.duration)
                    let range = CMTimeRange(start: .zero, duration: srcDur)
                    do {
                        try anchorTrack.insertTimeRange(range, of: srcAudio, at: .zero)
                        anchorTrack.scaleTimeRange(
                            CMTimeRange(start: .zero, duration: srcDur),
                            toDuration: CMTime(seconds: totalDuration, preferredTimescale: timescale)
                        )
                        let silentParams = AVMutableAudioMixInputParameters(track: anchorTrack)
                        silentParams.setVolume(0.0, at: .zero)
                        audioParamsByTrackID[anchorTrack.trackID] = silentParams
                    } catch {
                        print("Silent anchor insert error: \(error)")
                    }
                }
            }
        }

        let finalDuration = max(0.1, CMTimeGetSeconds(composition.duration).isFinite ? max(CMTimeGetSeconds(composition.duration), totalDuration) : totalDuration)
        let finalDurationTicks = max(Int64(1), Int64((finalDuration * Double(timescale)).rounded()))

        // Build non-overlapping time slices for custom PremiereVideoCompositor instructions
        var boundaries: Set<Int64> = [0, finalDurationTicks]

        let visibleVideoClips = sequence.clips.filter { clip in
            guard clip.isEnabled else { return false }
            guard let t = tracksByID[clip.trackID], t.kind == .video, t.isVisible else { return false }
            return clipActualRanges[clip.id] != nil
        }

        for clip in visibleVideoClips {
            guard let range = clipActualRanges[clip.id] else { continue }
            let s = max(Int64(0), min(finalDurationTicks, Int64((range.start * Double(timescale)).rounded())))
            let e = max(s, min(finalDurationTicks, Int64((range.end * Double(timescale)).rounded())))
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
                let matching = visibleVideoClips.filter { clip in
                    guard clip.trackID == track.id, let r = clipActualRanges[clip.id] else { return false }
                    return midSec >= r.start && midSec < r.end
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
                                transitionOutDuration: clip.transitionOutDuration,
                                keyframeTracks: clip.keyframeTracks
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
                                imageURL: clipImageURLs[clip.id],
                                keyframeTracks: clip.keyframeTracks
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

        if instructions.isEmpty {
            let fallbackRange = CMTimeRange(start: .zero, duration: CMTime(value: finalDurationTicks, timescale: timescale))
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
        audioMix.inputParameters = Array(audioParamsByTrackID.values)

        return BuiltComposition(
            composition: composition,
            videoComposition: videoComposition,
            audioMix: audioMix,
            totalDuration: finalDuration
        )
    }

    private static func applyAudioKeyframes(
        clip: TimelineClip,
        trackLinear: Double,
        effectiveDuration: Double,
        timescale: CMTimeScale,
        params: AVMutableAudioMixInputParameters
    ) {
        let insertAt = CMTime(seconds: max(0, clip.startTime), preferredTimescale: timescale)
        let volTrack = clip.keyframeTrack(for: .volume)
        if !volTrack.isEnabled || volTrack.keyframes.isEmpty {
            let gain = Float(max(0, min(2.0, clip.volume * trackLinear)))
            params.setVolume(gain, at: insertAt)
            return
        }

        let sorted = volTrack.sortedKeyframes
        let firstGain = Float(max(0, min(2.0, sorted[0].value * trackLinear)))
        params.setVolume(firstGain, at: insertAt)

        for i in 0..<(sorted.count - 1) {
            let k0 = sorted[i]
            let k1 = sorted[i + 1]
            let t0 = max(0, min(effectiveDuration, k0.localTime))
            let t1 = max(t0, min(effectiveDuration, k1.localTime))
            guard t1 > t0 + 0.01 else { continue }
            let startGain = Float(max(0, min(2.0, k0.value * trackLinear)))
            let endGain = Float(max(0, min(2.0, k1.value * trackLinear)))
            let rampRange = CMTimeRange(
                start: CMTime(seconds: clip.startTime + t0, preferredTimescale: timescale),
                duration: CMTime(seconds: t1 - t0, preferredTimescale: timescale)
            )
            params.setVolumeRamp(fromStartVolume: startGain, toEndVolume: endGain, timeRange: rampRange)
        }

        if let last = sorted.last {
            let lastTime = max(0, min(effectiveDuration, last.localTime))
            let lastGain = Float(max(0, min(2.0, last.value * trackLinear)))
            params.setVolume(lastGain, at: CMTime(seconds: clip.startTime + lastTime, preferredTimescale: timescale))
        }
    }

    private static func dbToLinear(_ db: Double) -> Double {
        if db <= -47.5 { return 0.0 }
        return pow(10.0, db / 20.0)
    }
}
