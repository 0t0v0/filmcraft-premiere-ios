import Foundation
import AVFoundation
import SwiftUI
import UIKit
import Combine

@MainActor
final class EditorStore: ObservableObject {
    // MARK: - Project State
    @Published var project: FilmCraftProject
    @Published var mode: EditorMode = .edit
    @Published var workspace: PremiereWorkspace = .editing
    @Published var activeTool: PremiereTool = .selection
    @Published var focusedPanel: FocusedPanel = .timeline

    @Published var topLeftTab: TopLeftTab = .sourceMonitor
    @Published var bottomLeftTab: BottomLeftTab = .project
    @Published var rightInspectorTab: RightInspectorTab = .lumetriColor

    // MARK: - Selection & Navigation
    @Published var selectedClipID: UUID? = nil
    @Published var selectedMediaID: UUID? = nil
    @Published var sourceInTime: Double = 0.0
    @Published var sourceOutTime: Double = 0.0
    @Published var sourceCurrentTime: Double = 0.0
    @Published var isSourcePlaying: Bool = false

    // MARK: - Timeline Playback & View
    @Published var currentTime: Double = 0.0
    @Published var isPlaying: Bool = false
    @Published var pixelsPerSecond: Double = 52.0
    @Published var snapEnabled: Bool = true
    @Published var linkedSelection: Bool = true
    @Published var showSafeMargins: Bool = false
    @Published var programZoomLabel: String = "Fit"

    // MARK: - Meters & Status
    @Published var leftMeterLevel: Double = 0.0
    @Published var rightMeterLevel: Double = 0.0
    @Published var toastMessage: String? = nil

    // MARK: - History
    @Published var undoStack: [HistoryEntry] = []
    @Published var redoStack: [HistoryEntry] = []

    // MARK: - Media Caches
    @Published var thumbnails: [UUID: UIImage] = [:]
    @Published var waveforms: [UUID: [Float]] = [:]

    // MARK: - Players & Engines
    let programPlayer = AVPlayer()
    let sourcePlayer = AVPlayer()
    let exportEngine = VideoExportEngine()
    let voiceoverRecorder = VoiceoverRecorder()

    private var timeObserverToken: Any?
    private var sourceTimeObserverToken: Any?
    private var meterTimer: Timer?
    private var isRebuildingComposition = false

    init() {
        if let saved = MediaManager.shared.loadProject() {
            self.project = saved
        } else {
            self.project = FilmCraftProject()
        }
        setupPlayerObservers()
        rebuildProgramComposition(seekTo: 0.0)
        loadAllMediaPreviews()
    }

    // MARK: - Derived Helpers
    var selectedClip: TimelineClip? {
        guard let id = selectedClipID else { return nil }
        return project.sequence.clips.first { $0.id == id }
    }

    var selectedMedia: MediaAssetItem? {
        guard let id = selectedMediaID else { return nil }
        return project.mediaAssets.first { $0.id == id }
    }

    var targetedVideoTrack: TimelineTrack? {
        project.sequence.tracks.first { $0.kind == .video && $0.isTargeted }
            ?? project.sequence.tracks.first { $0.kind == .video && $0.index == 1 }
    }

    var targetedAudioTrack: TimelineTrack? {
        project.sequence.tracks.first { $0.kind == .audio && $0.isTargeted }
            ?? project.sequence.tracks.first { $0.kind == .audio && $0.index == 1 }
    }

    // MARK: - Workspace Switching (Authentic Premiere Pro Behavior)
    func switchWorkspace(_ newWorkspace: PremiereWorkspace) {
        workspace = newWorkspace
        switch newWorkspace {
        case .assembly:
            bottomLeftTab = .project
            topLeftTab = .sourceMonitor
        case .editing:
            topLeftTab = selectedClipID != nil ? .effectControls : .sourceMonitor
            bottomLeftTab = .project
        case .color:
            rightInspectorTab = .lumetriColor
            focusedPanel = .inspector
        case .effects:
            rightInspectorTab = .effects
            topLeftTab = .effectControls
            focusedPanel = .inspector
        case .audio:
            rightInspectorTab = .essentialSound
            topLeftTab = .audioClipMixer
            focusedPanel = .inspector
        case .captions:
            rightInspectorTab = .graphics
            focusedPanel = .inspector
        }
    }

    // MARK: - Undo / Redo & Persistence
    private func recordHistory(_ actionName: String) {
        undoStack.append(HistoryEntry(actionName: actionName, timestamp: Date(), snapshot: project))
        if undoStack.count > 40 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    func undo() {
        guard let last = undoStack.popLast() else { return }
        redoStack.append(HistoryEntry(actionName: last.actionName, timestamp: Date(), snapshot: project))
        project = last.snapshot
        saveAndRebuild()
        showToast("Undo: \(last.actionName)")
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(HistoryEntry(actionName: next.actionName, timestamp: Date(), snapshot: project))
        project = next.snapshot
        saveAndRebuild()
        showToast("Redo: \(next.actionName)")
    }

    func saveProject() {
        project.updatedAt = Date()
        MediaManager.shared.saveProject(project)
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    // MARK: - Media Import & Generators
    func importMedia(from urls: [URL], autoAddToTimeline: Bool = false) {
        Task {
            var addedCount = 0
            for url in urls {
                do {
                    let item = try await MediaManager.shared.importMediaFile(from: url)
                    self.recordHistory("Import \(item.name)")
                    self.project.mediaAssets.append(item)
                    self.loadPreview(for: item)
                    if self.selectedMediaID == nil {
                        self.selectMediaForSourceMonitor(item)
                    }
                    if autoAddToTimeline {
                        self.appendMediaToTimeline(item, recordUndo: false)
                    }
                    addedCount += 1
                } catch {
                    self.showToast("Import error: \(error.localizedDescription)")
                }
            }
            if addedCount > 0 {
                self.saveProject()
                self.showToast("Imported \(addedCount) media item(s)")
            }
        }
    }

    func createSampleBarsAndTone() {
        Task {
            do {
                showToast("Generating SMPTE HD Bars...")
                let item = try await MediaManager.shared.generateSMPTEColorBarsClip(duration: 6.0)
                recordHistory("Generate SMPTE Bars")
                project.mediaAssets.append(item)
                loadPreview(for: item)
                selectMediaForSourceMonitor(item)
                appendMediaToTimeline(item, recordUndo: false)
                saveAndRebuild()
                showToast("Added SMPTE HD Color Bars")
            } catch {
                showToast("Generator failed: \(error.localizedDescription)")
            }
        }
    }

    func loadAllMediaPreviews() {
        for item in project.mediaAssets {
            loadPreview(for: item)
        }
    }

    private func loadPreview(for item: MediaAssetItem) {
        Task {
            if let img = await MediaManager.shared.thumbnail(for: item) {
                self.thumbnails[item.id] = img
            }
            if item.hasAudio {
                let wf = await MediaManager.shared.waveformSamples(for: item)
                if !wf.isEmpty {
                    self.waveforms[item.id] = wf
                }
            }
        }
    }

    // MARK: - Source Monitor
    func selectMediaForSourceMonitor(_ item: MediaAssetItem) {
        selectedMediaID = item.id
        sourceInTime = 0.0
        sourceOutTime = item.duration
        sourceCurrentTime = 0.0
        isSourcePlaying = false
        sourcePlayer.pause()

        if item.kind == .video || item.kind == .audio {
            let url = MediaManager.shared.fileURL(for: item.relativePath)
            let playerItem = AVPlayerItem(url: url)
            sourcePlayer.replaceCurrentItem(with: playerItem)
        } else {
            sourcePlayer.replaceCurrentItem(with: nil)
        }
    }

    func toggleSourcePlayback() {
        guard let item = selectedMedia, item.kind == .video || item.kind == .audio else { return }
        if isSourcePlaying {
            sourcePlayer.pause()
            isSourcePlaying = false
        } else {
            if isPlaying { toggleProgramPlayback() }
            if sourceCurrentTime >= item.duration - 0.05 {
                seekSource(to: sourceInTime)
            }
            sourcePlayer.play()
            isSourcePlaying = true
        }
    }

    func seekSource(to seconds: Double) {
        let dur = selectedMedia?.duration ?? 0
        let clamped = max(0, min(seconds, dur))
        sourceCurrentTime = clamped
        sourcePlayer.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func markSourceIn() {
        sourceInTime = sourceCurrentTime
        if sourceOutTime <= sourceInTime + 0.1 {
            sourceOutTime = selectedMedia?.duration ?? sourceInTime + 1.0
        }
        showToast("Mark In: \(TimecodeFormatter.format(seconds: sourceInTime))")
    }

    func markSourceOut() {
        sourceOutTime = max(sourceInTime + 0.1, sourceCurrentTime)
        showToast("Mark Out: \(TimecodeFormatter.format(seconds: sourceOutTime))")
    }

    // MARK: - Timeline Clip Operations
    func insertFromSourceMonitor(overwrite: Bool) {
        guard let media = selectedMedia else {
            showToast("Select a clip in Project Bin first")
            return
        }
        let targetTrack: TimelineTrack? = (media.kind == .audio) ? targetedAudioTrack : targetedVideoTrack
        guard let track = targetTrack else { return }
        guard !track.isLocked else {
            showToast("Track \(track.name) is locked")
            return
        }

        let inPt = max(0, min(sourceInTime, max(0, media.duration - 0.1)))
        let outPt = sourceOutTime > inPt + 0.1 ? min(sourceOutTime, media.duration) : media.duration
        let clipDur = max(0.2, outPt - inPt)

        recordHistory(overwrite ? "Overwrite \(media.name)" : "Insert \(media.name)")

        if !overwrite {
            // Shift clips on target track at or after playhead to the right
            for idx in project.sequence.clips.indices {
                if project.sequence.clips[idx].trackID == track.id && project.sequence.clips[idx].startTime >= currentTime - 0.01 {
                    project.sequence.clips[idx].startTime += clipDur
                }
            }
        }

        let newClip = TimelineClip(
            mediaAssetID: media.id,
            name: media.name,
            kind: media.kind,
            trackID: track.id,
            startTime: max(0, currentTime),
            sourceStart: inPt,
            duration: clipDur,
            labelColor: media.labelColor
        )
        project.sequence.clips.append(newClip)
        selectedClipID = newClip.id
        currentTime = newClip.endTime
        saveAndRebuild(seekTo: newClip.startTime)
        showToast(overwrite ? "Overwrote \(media.name) on \(track.name)" : "Inserted \(media.name) on \(track.name)")
    }

    func appendMediaToTimeline(_ media: MediaAssetItem, recordUndo: Bool = true) {
        let targetTrack: TimelineTrack? = (media.kind == .audio) ? targetedAudioTrack : targetedVideoTrack
        guard let track = targetTrack else { return }
        guard !track.isLocked else {
            showToast("Track \(track.name) is locked")
            return
        }
        if recordUndo { recordHistory("Add \(media.name)") }

        let endOfTrack = project.sequence.clips
            .filter { $0.trackID == track.id }
            .map { $0.endTime }
            .max() ?? 0.0

        let clip = TimelineClip(
            mediaAssetID: media.id,
            name: media.name,
            kind: media.kind,
            trackID: track.id,
            startTime: endOfTrack,
            sourceStart: 0.0,
            duration: max(0.5, media.duration),
            labelColor: media.labelColor
        )
        project.sequence.clips.append(clip)
        selectedClipID = clip.id
        saveAndRebuild(seekTo: clip.startTime)
    }

    func addGraphicTitleAtPlayhead(text: String = "Premiere Pro Title", subtitle: String = "FilmCraft iOS") {
        let graphicTrack = project.sequence.tracks.first { $0.kind == .video && $0.index == 2 }
            ?? targetedVideoTrack
        guard let track = graphicTrack else { return }
        guard !track.isLocked else {
            showToast("Track \(track.name) is locked")
            return
        }

        recordHistory("Add Graphic Title")
        let clip = TimelineClip(
            mediaAssetID: nil,
            name: text,
            kind: .graphic,
            trackID: track.id,
            startTime: max(0, currentTime),
            sourceStart: 0.0,
            duration: 4.0,
            labelColor: .magenta,
            transitionIn: .crossDissolve,
            transitionInDuration: 0.35,
            transitionOut: .crossDissolve,
            transitionOutDuration: 0.35,
            graphic: GraphicStyle(text: text, subtitle: subtitle)
        )
        project.sequence.clips.append(clip)
        selectedClipID = clip.id
        rightInspectorTab = .graphics
        saveAndRebuild(seekTo: clip.startTime)
        showToast("Added Graphic on \(track.name)")
    }

    func razorSplitClip(_ clipID: UUID, at splitTime: Double) {
        guard let index = project.sequence.clips.firstIndex(where: { $0.id == clipID }) else { return }
        let clip = project.sequence.clips[index]
        guard let track = project.sequence.tracks.first(where: { $0.id == clip.trackID }), !track.isLocked else {
            showToast("Track is locked")
            return
        }
        let minEdge = 0.15
        guard splitTime > clip.startTime + minEdge && splitTime < clip.endTime - minEdge else {
            showToast("Move playhead inside clip to cut")
            return
        }

        recordHistory("Razor Cut \(clip.name)")

        let leftDur = splitTime - clip.startTime
        let rightDur = clip.duration - leftDur

        var leftClip = clip
        leftClip.duration = leftDur
        leftClip.transitionOut = .none

        var rightClip = clip
        rightClip.id = UUID()
        rightClip.startTime = splitTime
        rightClip.sourceStart = clip.sourceStart + leftDur * clip.speed
        rightClip.duration = rightDur
        rightClip.transitionIn = .none

        project.sequence.clips[index] = leftClip
        project.sequence.clips.insert(rightClip, at: index + 1)
        selectedClipID = rightClip.id
        saveAndRebuild(seekTo: splitTime)
        showToast("Cut at \(TimecodeFormatter.format(seconds: splitTime))")
    }

    func razorSplitAtPlayhead() {
        if let selID = selectedClipID,
           let clip = project.sequence.clips.first(where: { $0.id == selID }),
           currentTime > clip.startTime + 0.15 && currentTime < clip.endTime - 0.15 {
            razorSplitClip(selID, at: currentTime)
            return
        }
        // Otherwise cut any unlocked clip under playhead
        let targets = project.sequence.clips.filter { clip in
            let unlocked = !(project.sequence.tracks.first(where: { $0.id == clip.trackID })?.isLocked ?? false)
            return unlocked && currentTime > clip.startTime + 0.15 && currentTime < clip.endTime - 0.15
        }
        guard !targets.isEmpty else {
            showToast("No clip under playhead to cut")
            return
        }
        for c in targets {
            razorSplitClip(c.id, at: currentTime)
        }
    }

    func deleteSelectedClip(ripple: Bool) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        let removed = project.sequence.clips[idx]
        guard !(project.sequence.tracks.first(where: { $0.id == removed.trackID })?.isLocked ?? false) else {
            showToast("Track is locked")
            return
        }

        recordHistory(ripple ? "Ripple Delete \(removed.name)" : "Delete \(removed.name)")
        project.sequence.clips.remove(at: idx)

        if ripple {
            for i in project.sequence.clips.indices {
                if project.sequence.clips[i].trackID == removed.trackID &&
                    project.sequence.clips[i].startTime >= removed.endTime - 0.01 {
                    project.sequence.clips[i].startTime = max(0, project.sequence.clips[i].startTime - removed.duration)
                }
            }
        }
        selectedClipID = nil
        saveAndRebuild(seekTo: min(currentTime, project.sequence.duration))
        showToast(ripple ? "Ripple Deleted" : "Deleted Clip")
    }

    func duplicateSelectedClip() {
        guard let clip = selectedClip else { return }
        recordHistory("Duplicate \(clip.name)")
        var copy = clip
        copy.id = UUID()
        copy.startTime = clip.endTime
        project.sequence.clips.append(copy)
        selectedClipID = copy.id
        saveAndRebuild(seekTo: copy.startTime)
        showToast("Duplicated \(clip.name)")
    }

    func moveClip(_ clipID: UUID, toNewStart rawStart: Double, targetTrackID: UUID? = nil) {
        guard let idx = project.sequence.clips.firstIndex(where: { $0.id == clipID }) else { return }
        let clip = project.sequence.clips[idx]
        let destTrackID = targetTrackID ?? clip.trackID
        guard !(project.sequence.tracks.first(where: { $0.id == destTrackID })?.isLocked ?? false) else { return }

        var newStart = max(0, rawStart)
        if snapEnabled {
            let snapThreshold = 10.0 / max(10.0, pixelsPerSecond)
            if abs(newStart - currentTime) < snapThreshold {
                newStart = currentTime
            }
            for other in project.sequence.clips where other.id != clipID {
                if abs(newStart - other.endTime) < snapThreshold {
                    newStart = other.endTime
                } else if abs((newStart + clip.duration) - other.startTime) < snapThreshold {
                    newStart = max(0, other.startTime - clip.duration)
                }
            }
        }

        project.sequence.clips[idx].startTime = newStart
        project.sequence.clips[idx].trackID = destTrackID
    }

    func commitClipEdit(actionName: String) {
        saveAndRebuild(seekTo: currentTime)
        showToast(actionName)
    }

    func trimClipStart(_ clipID: UUID, deltaSeconds: Double) {
        guard let idx = project.sequence.clips.firstIndex(where: { $0.id == clipID }) else { return }
        var clip = project.sequence.clips[idx]
        let maxShift = clip.duration - 0.2
        let minShift = -min(clip.startTime, clip.sourceStart / max(0.25, clip.speed))
        let clamped = max(minShift, min(maxShift, deltaSeconds))
        clip.startTime += clamped
        clip.sourceStart = max(0, clip.sourceStart + clamped * clip.speed)
        clip.duration -= clamped
        project.sequence.clips[idx] = clip
    }

    func trimClipEnd(_ clipID: UUID, deltaSeconds: Double) {
        guard let idx = project.sequence.clips.firstIndex(where: { $0.id == clipID }) else { return }
        var clip = project.sequence.clips[idx]
        var maxDuration = 300.0
        if let mediaID = clip.mediaAssetID,
           let media = project.mediaAssets.first(where: { $0.id == mediaID }),
           media.kind == .video || media.kind == .audio {
            maxDuration = max(0.2, (media.duration - clip.sourceStart) / max(0.25, clip.speed))
        }
        clip.duration = max(0.2, min(maxDuration, clip.duration + deltaSeconds))
        project.sequence.clips[idx] = clip
    }

    func updateSelectedClip(_ transform: (inout TimelineClip) -> Void, rebuildNow: Bool = true) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        transform(&project.sequence.clips[idx])
        if rebuildNow {
            saveAndRebuild(seekTo: currentTime)
        }
    }

    func updateTrack(_ trackID: UUID, _ transform: (inout TimelineTrack) -> Void) {
        guard let idx = project.sequence.tracks.firstIndex(where: { $0.id == trackID }) else { return }
        transform(&project.sequence.tracks[idx])
        saveAndRebuild(seekTo: currentTime)
    }

    func setTargetTrack(_ trackID: UUID) {
        guard let target = project.sequence.tracks.first(where: { $0.id == trackID }) else { return }
        for idx in project.sequence.tracks.indices {
            if project.sequence.tracks[idx].kind == target.kind {
                project.sequence.tracks[idx].isTargeted = (project.sequence.tracks[idx].id == trackID)
            }
        }
    }

    func addMarkerAtPlayhead(name: String? = nil) {
        recordHistory("Add Marker")
        let count = project.sequence.markers.count + 1
        let marker = TimelineMarker(
            time: currentTime,
            name: name ?? "Marker \(count)"
        )
        project.sequence.markers.append(marker)
        saveProject()
        showToast("Added \(marker.name) at \(TimecodeFormatter.format(seconds: currentTime))")
    }

    // MARK: - Voiceover Recording directly onto Audio Track
    func toggleVoiceoverRecording(on trackID: UUID) {
        if voiceoverRecorder.isRecording {
            if let recordedURL = voiceoverRecorder.stopRecording() {
                Task {
                    do {
                        let item = try await MediaManager.shared.inspectAsset(
                            at: recordedURL,
                            relativePath: recordedURL.lastPathComponent,
                            displayName: "Voiceover \(self.project.mediaAssets.count + 1)"
                        )
                        self.recordHistory("Record Voiceover")
                        self.project.mediaAssets.append(item)
                        self.loadPreview(for: item)
                        let clip = TimelineClip(
                            mediaAssetID: item.id,
                            name: item.name,
                            kind: .audio,
                            trackID: trackID,
                            startTime: max(0, self.currentTime - item.duration),
                            sourceStart: 0,
                            duration: item.duration,
                            labelColor: .forest
                        )
                        self.project.sequence.clips.append(clip)
                        self.selectedClipID = clip.id
                        self.saveAndRebuild(seekTo: clip.startTime)
                        self.showToast("Voiceover added to timeline")
                    } catch {
                        self.showToast("Voiceover error: \(error.localizedDescription)")
                    }
                }
            }
        } else {
            if voiceoverRecorder.startRecording() {
                showToast("Recording Voiceover...")
            } else {
                showToast("Microphone permission required")
            }
        }
    }

    // MARK: - Program Playback & Composition Rebuild
    func saveAndRebuild(seekTo targetTime: Double? = nil) {
        saveProject()
        rebuildProgramComposition(seekTo: targetTime ?? currentTime)
    }

    func rebuildProgramComposition(seekTo targetTime: Double) {
        guard !isRebuildingComposition else { return }
        isRebuildingComposition = true
        defer { isRebuildingComposition = false }

        let wasPlaying = isPlaying
        if wasPlaying {
            programPlayer.pause()
        }

        let built = CompositionBuilder.build(project: project)
        let playerItem = AVPlayerItem(asset: built.composition)
        playerItem.videoComposition = built.videoComposition
        playerItem.audioMix = built.audioMix

        programPlayer.replaceCurrentItem(with: playerItem)
        let clamped = max(0, min(targetTime, max(0.05, built.totalDuration)))
        currentTime = clamped
        programPlayer.seek(
            to: CMTime(seconds: clamped, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        if wasPlaying {
            programPlayer.play()
        }
    }

    func toggleProgramPlayback() {
        if isPlaying {
            programPlayer.pause()
            isPlaying = false
            leftMeterLevel = 0
            rightMeterLevel = 0
        } else {
            if isSourcePlaying {
                sourcePlayer.pause()
                isSourcePlaying = false
            }
            if currentTime >= project.sequence.duration - 0.08 {
                seekProgram(to: 0.0)
            }
            programPlayer.play()
            isPlaying = true
        }
    }

    func seekProgram(to seconds: Double) {
        let clamped = max(0, min(seconds, project.sequence.duration))
        currentTime = clamped
        programPlayer.seek(
            to: CMTime(seconds: clamped, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    func stepFrame(delta: Int) {
        if isPlaying { toggleProgramPlayback() }
        let frameDur = 1.0 / max(1.0, project.sequence.fps)
        seekProgram(to: currentTime + Double(delta) * frameDur)
    }

    func exportCurrentFrameSnapshot() {
        guard let item = programPlayer.currentItem,
              let asset = item.asset as? AVMutableComposition else {
            showToast("No active frame to export")
            return
        }
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        let t = CMTime(seconds: currentTime, preferredTimescale: 600)
        gen.generateCGImageAsynchronously(for: t) { cgImg, _, _ in
            Task { @MainActor in
                if let cgImg = cgImg {
                    let uiImg = UIImage(cgImage: cgImg)
                    UIImageWriteToSavedPhotosAlbum(uiImg, nil, nil, nil)
                    self.showToast("Exported frame snapshot to Photos")
                } else {
                    self.showToast("Could not capture frame")
                }
            }
        }
    }

    private func setupPlayerObservers() {
        let interval = CMTime(seconds: 1.0 / 30.0, preferredTimescale: 600)
        timeObserverToken = programPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self = self, self.isPlaying else { return }
                let sec = CMTimeGetSeconds(time)
                if sec.isFinite {
                    self.currentTime = sec
                    if sec >= self.project.sequence.duration - 0.04 {
                        self.programPlayer.pause()
                        self.isPlaying = false
                        self.leftMeterLevel = 0
                        self.rightMeterLevel = 0
                    }
                }
            }
        }

        sourceTimeObserverToken = sourcePlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self = self, self.isSourcePlaying else { return }
                let sec = CMTimeGetSeconds(time)
                if sec.isFinite {
                    self.sourceCurrentTime = sec
                }
            }
        }

        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                if self.voiceoverRecorder.isRecording {
                    let lvl = Double(self.voiceoverRecorder.inputLevel)
                    self.leftMeterLevel = lvl
                    self.rightMeterLevel = lvl
                    return
                }
                guard self.isPlaying else {
                    self.leftMeterLevel *= 0.6
                    self.rightMeterLevel *= 0.6
                    return
                }
                // Check if any active audio-bearing clip is playing at currentTime
                let hasActiveAudio = self.project.sequence.clips.contains { clip in
                    guard clip.isEnabled && !clip.isMuted else { return false }
                    guard self.currentTime >= clip.startTime && self.currentTime <= clip.endTime else { return false }
                    if clip.kind == .audio { return true }
                    if let mid = clip.mediaAssetID,
                       let asset = self.project.mediaAssets.first(where: { $0.id == mid }) {
                        return asset.hasAudio
                    }
                    return false
                }
                if hasActiveAudio {
                    let base = 0.58 + Double.random(in: -0.22...0.28)
                    self.leftMeterLevel = max(0.05, min(0.96, base))
                    self.rightMeterLevel = max(0.05, min(0.96, base + Double.random(in: -0.08...0.08)))
                } else {
                    self.leftMeterLevel *= 0.5
                    self.rightMeterLevel *= 0.5
                }
            }
        }
    }
}
