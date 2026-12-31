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
    @Published var pixelsPerSecond: Double = 46.0
    @Published var snapEnabled: Bool = true
    @Published var linkedSelection: Bool = true
    @Published var showSafeMargins: Bool = false
    @Published var programZoomLabel: String = "ملاءمة"

    // MARK: - Meters, Loading & Status
    @Published var leftMeterLevel: Double = 0.0
    @Published var rightMeterLevel: Double = 0.0
    @Published var toastMessage: String? = nil
    @Published var isImporting: Bool = false
    @Published var importingLabel: String = ""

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
    private var endObserver: NSObjectProtocol?
    private var meterTimer: Timer?
    private var liveRebuildTask: Task<Void, Never>?
    private var isRebuildingComposition = false

    init() {
        if var saved = MediaManager.shared.loadProject() {
            if saved.name == "FilmCraft Premiere Project" {
                saved.name = "مشروع فيلم كرافت بريمير"
            }
            if saved.sequence.name == "Sequence 01" {
                saved.sequence.name = "التسلسل 01"
            }
            self.project = saved
        } else {
            self.project = FilmCraftProject()
        }
        migrateLegacyEmbeddedAudioClips()
        setupPlayerObservers()
        rebuildProgramComposition(seekTo: 0.0)
        loadAllMediaPreviews()
    }

    /// Upgrade any saved v1.0.x video clip (that had embedded audio) into authentic Premiere separated V1 + linked A1 clips
    private func migrateLegacyEmbeddedAudioClips() {
        guard let a1Track = project.sequence.tracks.first(where: { $0.kind == .audio && $0.index == 1 }) else { return }
        let assetsByID = Dictionary(uniqueKeysWithValues: project.mediaAssets.map { ($0.id, $0) })
        var didMigrate = false

        let existingVideoClips = project.sequence.clips.filter { $0.kind == .video && $0.linkedClipID == nil }
        for vClip in existingVideoClips {
            guard let mid = vClip.mediaAssetID,
                  let asset = assetsByID[mid],
                  asset.hasAudio else { continue }
            let alreadyHasAudio = project.sequence.clips.contains {
                $0.kind == .audio && $0.mediaAssetID == mid && abs($0.startTime - vClip.startTime) < 0.05
            }
            guard !alreadyHasAudio else { continue }

            let aClip = TimelineClip(
                mediaAssetID: mid,
                name: vClip.name,
                kind: .audio,
                trackID: a1Track.id,
                startTime: vClip.startTime,
                sourceStart: vClip.sourceStart,
                duration: vClip.duration,
                speed: vClip.speed,
                volume: vClip.volume,
                isMuted: vClip.isMuted,
                isEnabled: vClip.isEnabled,
                labelColor: .caribbean,
                linkedClipID: vClip.id
            )
            if let vIdx = project.sequence.clips.firstIndex(where: { $0.id == vClip.id }) {
                project.sequence.clips[vIdx].linkedClipID = aClip.id
            }
            project.sequence.clips.append(aClip)
            didMigrate = true
        }
        if didMigrate {
            saveProject()
        }
    }

    // MARK: - Derived Helpers
    var selectedClip: TimelineClip? {
        guard let id = selectedClipID else { return nil }
        return project.sequence.clips.first { $0.id == id }
    }

    func linkedPartner(for clip: TimelineClip) -> TimelineClip? {
        guard linkedSelection, let partnerID = clip.linkedClipID else { return nil }
        return project.sequence.clips.first { $0.id == partnerID }
    }

    func isClipLinkedToSelection(_ clipID: UUID) -> Bool {
        guard linkedSelection, let sel = selectedClip else { return false }
        return sel.linkedClipID == clipID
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
    func recordHistory(_ actionName: String) {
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
        showToast("تراجع: \(last.actionName)")
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(HistoryEntry(actionName: next.actionName, timestamp: Date(), snapshot: project))
        project = next.snapshot
        saveAndRebuild()
        showToast("إعادة: \(next.actionName)")
    }

    func saveProject() {
        project.updatedAt = Date()
        MediaManager.shared.saveProject(project)
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    func beginImporting(count: Int) {
        isImporting = true
        importingLabel = count == 1 ? "جاري استيراد الفيديو..." : "جاري استيراد \(count) عناصر..."
    }

    // MARK: - Media Import & Generators
    func importMedia(from urls: [URL], autoAddToTimeline: Bool = true) {
        if urls.isEmpty {
            isImporting = false
            importingLabel = ""
            showToast("تعذر تحميل الوسائط المختارة")
            return
        }

        isImporting = true
        importingLabel = urls.count == 1 ? "جاري الإضافة للتايملاين..." : "جاري إضافة \(urls.count) عناصر..."

        Task {
            var addedCount = 0
            var firstAddedStart: Double? = nil

            for url in urls {
                do {
                    let item = try await MediaManager.shared.importMediaFile(from: url)
                    self.recordHistory("استيراد \(item.name)")
                    self.project.mediaAssets.append(item)
                    self.loadPreview(for: item)
                    self.selectMediaForSourceMonitor(item)

                    if autoAddToTimeline {
                        let placedStart = self.appendMediaToTimelineRaw(item)
                        if firstAddedStart == nil {
                            firstAddedStart = placedStart
                        }
                    }
                    addedCount += 1
                } catch {
                    self.showToast("خطأ بالاستيراد: \(error.localizedDescription)")
                }
            }

            self.isImporting = false
            self.importingLabel = ""

            if addedCount > 0 {
                if autoAddToTimeline {
                    self.saveAndRebuild(seekTo: firstAddedStart ?? self.currentTime)
                    self.showToast("تمت إضافة \(addedCount) مقطع للتايملاين")
                } else {
                    self.saveProject()
                    self.showToast("تم استيراد \(addedCount) عنصر للمشروع")
                }
            }
        }
    }

    func createSampleBarsAndTone() {
        isImporting = true
        importingLabel = "جاري إنشاء ألوان الاختبار..."
        Task {
            do {
                let item = try await MediaManager.shared.generateSMPTEColorBarsClip(duration: 6.0)
                recordHistory("إنشاء ألوان اختبار")
                project.mediaAssets.append(item)
                loadPreview(for: item)
                selectMediaForSourceMonitor(item)
                let start = appendMediaToTimelineRaw(item)
                isImporting = false
                importingLabel = ""
                saveAndRebuild(seekTo: start)
                showToast("تمت إضافة ألوان الاختبار للتايملاين")
            } catch {
                isImporting = false
                importingLabel = ""
                showToast("تعذر الإنشاء: \(error.localizedDescription)")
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
        showToast("نقطة البداية: \(TimecodeFormatter.format(seconds: sourceInTime))")
    }

    func markSourceOut() {
        sourceOutTime = max(sourceInTime + 0.1, sourceCurrentTime)
        showToast("نقطة النهاية: \(TimecodeFormatter.format(seconds: sourceOutTime))")
    }

    // MARK: - Timeline Clip Operations
    func insertFromSourceMonitor(overwrite: Bool) {
        guard let media = selectedMedia else {
            showToast("اختر مقطعاً من صندوق المشروع أولاً")
            return
        }
        let primaryTrack: TimelineTrack? = (media.kind == .audio) ? targetedAudioTrack : targetedVideoTrack
        guard let track = primaryTrack else { return }
        guard !track.isLocked else {
            showToast("المسار \(track.name) مقفل")
            return
        }

        let inPt = max(0, min(sourceInTime, max(0, media.duration - 0.1)))
        let outPt = sourceOutTime > inPt + 0.1 ? min(sourceOutTime, media.duration) : media.duration
        let clipDur = max(0.2, outPt - inPt)
        let shouldAddAudio = (media.kind == .video && media.hasAudio)
        let audioTrack = shouldAddAudio ? targetedAudioTrack : nil

        recordHistory(overwrite ? "استبدال \(media.name)" : "إدراج \(media.name)")

        if !overwrite {
            for idx in project.sequence.clips.indices {
                let onPrimary = project.sequence.clips[idx].trackID == track.id
                let onAudio = (audioTrack != nil && project.sequence.clips[idx].trackID == audioTrack!.id && !(audioTrack!.isLocked))
                if (onPrimary || onAudio) && project.sequence.clips[idx].startTime >= currentTime - 0.01 {
                    project.sequence.clips[idx].startTime += clipDur
                }
            }
        }

        let insertStart = max(0, currentTime)
        var newClip = TimelineClip(
            mediaAssetID: media.id,
            name: media.name,
            kind: media.kind,
            trackID: track.id,
            startTime: insertStart,
            sourceStart: inPt,
            duration: clipDur,
            labelColor: media.labelColor
        )

        if let aTrack = audioTrack, !aTrack.isLocked {
            let audioClip = TimelineClip(
                mediaAssetID: media.id,
                name: media.name,
                kind: .audio,
                trackID: aTrack.id,
                startTime: insertStart,
                sourceStart: inPt,
                duration: clipDur,
                labelColor: .caribbean,
                linkedClipID: newClip.id
            )
            newClip.linkedClipID = audioClip.id
            project.sequence.clips.append(newClip)
            project.sequence.clips.append(audioClip)
            selectedClipID = newClip.id
            saveAndRebuild(seekTo: insertStart)
            showToast("تمت إضافة \(media.name) على \(track.name) + \(aTrack.name)")
        } else {
            project.sequence.clips.append(newClip)
            selectedClipID = newClip.id
            saveAndRebuild(seekTo: insertStart)
            showToast(overwrite ? "تم استبدال \(media.name) على \(track.name)" : "تم إدراج \(media.name) على \(track.name)")
        }
    }

    @discardableResult
    private func appendMediaToTimelineRaw(_ media: MediaAssetItem) -> Double {
        let primaryTrack: TimelineTrack? = (media.kind == .audio) ? targetedAudioTrack : targetedVideoTrack
        guard let track = primaryTrack else { return currentTime }
        guard !track.isLocked else {
            showToast("المسار \(track.name) مقفل")
            return currentTime
        }

        let endOfPrimary = project.sequence.clips
            .filter { $0.trackID == track.id }
            .map { $0.endTime }
            .max() ?? 0.0

        // Authentic Premiere Pro behavior: videos with audio place Video on V1 and Linked Audio on A1!
        if media.kind == .video && media.hasAudio, let aTrack = targetedAudioTrack, !aTrack.isLocked {
            let endOfAudio = project.sequence.clips
                .filter { $0.trackID == aTrack.id }
                .map { $0.endTime }
                .max() ?? 0.0
            let alignedStart = max(endOfPrimary, endOfAudio)
            let dur = max(0.5, media.duration)

            var vClip = TimelineClip(
                mediaAssetID: media.id,
                name: media.name,
                kind: .video,
                trackID: track.id,
                startTime: alignedStart,
                sourceStart: 0.0,
                duration: dur,
                labelColor: media.labelColor
            )
            let aClip = TimelineClip(
                mediaAssetID: media.id,
                name: media.name,
                kind: .audio,
                trackID: aTrack.id,
                startTime: alignedStart,
                sourceStart: 0.0,
                duration: dur,
                labelColor: .caribbean,
                linkedClipID: vClip.id
            )
            vClip.linkedClipID = aClip.id
            project.sequence.clips.append(vClip)
            project.sequence.clips.append(aClip)
            selectedClipID = vClip.id
            return alignedStart
        }

        let clip = TimelineClip(
            mediaAssetID: media.id,
            name: media.name,
            kind: media.kind,
            trackID: track.id,
            startTime: endOfPrimary,
            sourceStart: 0.0,
            duration: max(0.5, media.duration),
            labelColor: media.labelColor
        )
        project.sequence.clips.append(clip)
        selectedClipID = clip.id
        return clip.startTime
    }

    func appendMediaToTimeline(_ media: MediaAssetItem, recordUndo: Bool = true) {
        if recordUndo { recordHistory("إضافة \(media.name)") }
        let start = appendMediaToTimelineRaw(media)
        saveAndRebuild(seekTo: start)
        showToast(media.kind == .video && media.hasAudio ? "تمت إضافة \(media.name) (فيديو + صوت)" : "تمت إضافة \(media.name) للتايملاين")
    }

    /// Authentic Adobe Premiere Pro "Unlink" — separates Video (V1) and Audio (A1) so each can be edited or deleted independently
    func unlinkSelectedClip() {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        guard let partnerID = project.sequence.clips[idx].linkedClipID else {
            showToast("المقطع مفصول بالفعل")
            return
        }
        recordHistory("فك ربط \(project.sequence.clips[idx].name)")
        project.sequence.clips[idx].linkedClipID = nil
        if let pIdx = project.sequence.clips.firstIndex(where: { $0.id == partnerID }) {
            project.sequence.clips[pIdx].linkedClipID = nil
        }
        saveProject()
        showToast("تم فك ربط الفيديو عن الصوت")
    }

    func addGraphicTitleAtPlayhead(text: String = "عنوان بريمير", subtitle: String = "فيلم كرافت") {
        let graphicTrack = project.sequence.tracks.first { $0.kind == .video && $0.index == 2 }
            ?? targetedVideoTrack
        guard let track = graphicTrack else { return }
        guard !track.isLocked else {
            showToast("المسار \(track.name) مقفل")
            return
        }

        recordHistory("إضافة عنوان نصي")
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
        showToast("تمت إضافة عنوان نصي على \(track.name)")
    }

    private func splitSingleClip(_ clip: TimelineClip, at splitTime: Double) -> (TimelineClip, TimelineClip) {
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

        if !clip.keyframeTracks.isEmpty {
            var leftTracks: [String: KeyframeTrack] = [:]
            var rightTracks: [String: KeyframeTrack] = [:]
            for (key, track) in clip.keyframeTracks where track.isEnabled && !track.keyframes.isEmpty {
                let prop = KeyframeProperty(rawValue: key)
                let base = prop.map { clip.baseValue(for: $0) } ?? track.keyframes[0].value
                let cutVal = track.evaluate(at: leftDur, fallback: base)

                var lKeys = track.sortedKeyframes.filter { $0.localTime <= leftDur }
                lKeys.append(KeyframePoint(localTime: leftDur, value: cutVal, interpolation: .easeInOut))
                leftTracks[key] = KeyframeTrack(isEnabled: true, keyframes: lKeys)

                var rKeys = [KeyframePoint(localTime: 0.0, value: cutVal, interpolation: .easeInOut)]
                for k in track.sortedKeyframes where k.localTime > leftDur {
                    rKeys.append(KeyframePoint(localTime: k.localTime - leftDur, value: k.value, interpolation: k.interpolation))
                }
                rightTracks[key] = KeyframeTrack(isEnabled: true, keyframes: rKeys)
            }
            leftClip.keyframeTracks = leftTracks
            rightClip.keyframeTracks = rightTracks
        }
        return (leftClip, rightClip)
    }

    func razorSplitClip(_ clipID: UUID, at splitTime: Double) {
        guard let index = project.sequence.clips.firstIndex(where: { $0.id == clipID }) else { return }
        let clip = project.sequence.clips[index]
        guard let track = project.sequence.tracks.first(where: { $0.id == clip.trackID }), !track.isLocked else {
            showToast("المسار مقفل")
            return
        }
        let minEdge = 0.12
        guard splitTime > clip.startTime + minEdge && splitTime < clip.endTime - minEdge else {
            showToast("حرّك مؤشر التشغيل داخل المقطع للقص")
            return
        }

        recordHistory("قص \(clip.name)")

        var (leftClip, rightClip) = splitSingleClip(clip, at: splitTime)

        // If Linked Selection is active and clip has a linked audio/video partner, split BOTH and link each half!
        if linkedSelection,
           let partnerID = clip.linkedClipID,
           let pIdx = project.sequence.clips.firstIndex(where: { $0.id == partnerID }) {
            let partner = project.sequence.clips[pIdx]
            let partnerUnlocked = !(project.sequence.tracks.first(where: { $0.id == partner.trackID })?.isLocked ?? false)
            if partnerUnlocked && splitTime > partner.startTime + minEdge && splitTime < partner.endTime - minEdge {
                var (leftPartner, rightPartner) = splitSingleClip(partner, at: splitTime)
                leftClip.linkedClipID = leftPartner.id
                leftPartner.linkedClipID = leftClip.id
                rightClip.linkedClipID = rightPartner.id
                rightPartner.linkedClipID = rightClip.id

                project.sequence.clips[index] = leftClip
                project.sequence.clips[pIdx] = leftPartner
                project.sequence.clips.append(rightClip)
                project.sequence.clips.append(rightPartner)
                selectedClipID = rightClip.id
                saveAndRebuild(seekTo: splitTime)
                showToast("تم قص الفيديو والصوت عند \(TimecodeFormatter.format(seconds: splitTime))")
                return
            }
        }

        // Unlinked or partner not covering split point
        rightClip.linkedClipID = nil
        project.sequence.clips[index] = leftClip
        project.sequence.clips.insert(rightClip, at: index + 1)
        selectedClipID = rightClip.id
        saveAndRebuild(seekTo: splitTime)
        showToast("تم القص عند \(TimecodeFormatter.format(seconds: splitTime))")
    }

    func razorSplitAtPlayhead() {
        if let selID = selectedClipID,
           let clip = project.sequence.clips.first(where: { $0.id == selID }),
           currentTime > clip.startTime + 0.12 && currentTime < clip.endTime - 0.12 {
            razorSplitClip(selID, at: currentTime)
            return
        }
        let targets = project.sequence.clips.filter { clip in
            let unlocked = !(project.sequence.tracks.first(where: { $0.id == clip.trackID })?.isLocked ?? false)
            return unlocked && currentTime > clip.startTime + 0.12 && currentTime < clip.endTime - 0.12
        }
        guard !targets.isEmpty else {
            showToast("ضع المؤشر الأزرق فوق مقطع للقص")
            return
        }
        var alreadySplit: Set<UUID> = []
        for c in targets {
            guard !alreadySplit.contains(c.id) else { continue }
            alreadySplit.insert(c.id)
            if linkedSelection, let pid = c.linkedClipID {
                alreadySplit.insert(pid)
            }
            razorSplitClip(c.id, at: currentTime)
        }
    }

    /// Premiere Pro "Q" — Trim Selected Clip's Start (In-Point) right to the Playhead (syncs linked V+A)
    func trimSelectedClipStartToPlayhead() {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        let clip = project.sequence.clips[idx]
        guard currentTime > clip.startTime + 0.05 && currentTime < clip.endTime - 0.15 else {
            showToast("حرّك المؤشر داخل المقطع لقص البداية")
            return
        }
        recordHistory("تشذيب بداية \(clip.name)")
        let delta = currentTime - clip.startTime
        project.sequence.clips[idx].startTime = currentTime
        project.sequence.clips[idx].sourceStart += delta * clip.speed
        project.sequence.clips[idx].duration -= delta

        if linkedSelection,
           let pid = clip.linkedClipID,
           let pIdx = project.sequence.clips.firstIndex(where: { $0.id == pid }) {
            let p = project.sequence.clips[pIdx]
            if currentTime > p.startTime + 0.05 && currentTime < p.endTime - 0.15 {
                let pDelta = currentTime - p.startTime
                project.sequence.clips[pIdx].startTime = currentTime
                project.sequence.clips[pIdx].sourceStart += pDelta * p.speed
                project.sequence.clips[pIdx].duration -= pDelta
            }
        }
        saveAndRebuild(seekTo: currentTime)
        showToast("تم قص البداية عند المؤشر")
    }

    /// Premiere Pro "W" — Trim Selected Clip's End (Out-Point) right to the Playhead (syncs linked V+A)
    func trimSelectedClipEndToPlayhead() {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        let clip = project.sequence.clips[idx]
        guard currentTime > clip.startTime + 0.15 && currentTime < clip.endTime - 0.05 else {
            showToast("حرّك المؤشر داخل المقطع لقص النهاية")
            return
        }
        recordHistory("تشذيب نهاية \(clip.name)")
        project.sequence.clips[idx].duration = currentTime - clip.startTime

        if linkedSelection,
           let pid = clip.linkedClipID,
           let pIdx = project.sequence.clips.firstIndex(where: { $0.id == pid }) {
            let p = project.sequence.clips[pIdx]
            if currentTime > p.startTime + 0.15 && currentTime < p.endTime - 0.05 {
                project.sequence.clips[pIdx].duration = currentTime - p.startTime
            }
        }
        saveAndRebuild(seekTo: max(clip.startTime, currentTime - 0.05))
        showToast("تم قص النهاية عند المؤشر")
    }

    /// Adjust clip speed and automatically recalculate clip duration proportionally (syncs linked V+A)
    func setSelectedClipSpeed(_ newSpeed: Double, commit: Bool = false) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        let clampedSpeed = max(0.25, min(4.0, newSpeed))
        var clip = project.sequence.clips[idx]
        let sourceSpan = max(0.1, clip.duration * clip.speed)
        clip.speed = clampedSpeed
        clip.duration = max(0.15, sourceSpan / clampedSpeed)
        project.sequence.clips[idx] = clip

        if linkedSelection,
           let pid = clip.linkedClipID,
           let pIdx = project.sequence.clips.firstIndex(where: { $0.id == pid }) {
            var p = project.sequence.clips[pIdx]
            let pSpan = max(0.1, p.duration * p.speed)
            p.speed = clampedSpeed
            p.duration = max(0.15, pSpan / clampedSpeed)
            project.sequence.clips[pIdx] = p
        }

        if commit {
            saveAndRebuild(seekTo: min(currentTime, clip.endTime))
        } else {
            scheduleLiveRebuild()
        }
    }

    func deleteSelectedClip(ripple: Bool) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        let removed = project.sequence.clips[idx]
        guard !(project.sequence.tracks.first(where: { $0.id == removed.trackID })?.isLocked ?? false) else {
            showToast("المسار مقفل")
            return
        }

        recordHistory(ripple ? "حذف متتابع \(removed.name)" : "حذف \(removed.name)")

        var toRemove: [TimelineClip] = [removed]
        if linkedSelection,
           let pid = removed.linkedClipID,
           let partner = project.sequence.clips.first(where: { $0.id == pid }) {
            let pUnlocked = !(project.sequence.tracks.first(where: { $0.id == partner.trackID })?.isLocked ?? false)
            if pUnlocked {
                toRemove.append(partner)
            }
        }

        let removeIDs = Set(toRemove.map { $0.id })
        project.sequence.clips.removeAll { removeIDs.contains($0.id) }

        // Clear any dangling link references
        for i in project.sequence.clips.indices {
            if let lid = project.sequence.clips[i].linkedClipID, removeIDs.contains(lid) {
                project.sequence.clips[i].linkedClipID = nil
            }
        }

        if ripple {
            for rem in toRemove {
                for i in project.sequence.clips.indices {
                    if project.sequence.clips[i].trackID == rem.trackID &&
                        project.sequence.clips[i].startTime >= rem.endTime - 0.01 {
                        project.sequence.clips[i].startTime = max(0, project.sequence.clips[i].startTime - rem.duration)
                    }
                }
            }
        }
        selectedClipID = nil
        saveAndRebuild(seekTo: min(currentTime, project.sequence.actualDuration))
        showToast(ripple ? "تم الحذف المتتابع" : "تم حذف المقطع")
    }

    func duplicateSelectedClip() {
        guard let clip = selectedClip else { return }
        recordHistory("تكرار \(clip.name)")
        var copy = clip
        copy.id = UUID()
        copy.startTime = clip.endTime
        copy.linkedClipID = nil

        if linkedSelection, let partner = linkedPartner(for: clip) {
            var partnerCopy = partner
            partnerCopy.id = UUID()
            partnerCopy.startTime = partner.endTime
            partnerCopy.linkedClipID = copy.id
            copy.linkedClipID = partnerCopy.id
            project.sequence.clips.append(copy)
            project.sequence.clips.append(partnerCopy)
        } else {
            project.sequence.clips.append(copy)
        }

        selectedClipID = copy.id
        saveAndRebuild(seekTo: copy.startTime)
        showToast("تم تكرار \(clip.name)")
    }

    /// Move clip using absolute start time and optional target track ID (syncs linked V+A horizontally!)
    func moveClip(_ clipID: UUID, toNewStart rawStart: Double, targetTrackID: UUID? = nil) {
        guard let idx = project.sequence.clips.firstIndex(where: { $0.id == clipID }) else { return }
        let clip = project.sequence.clips[idx]
        let destTrackID = targetTrackID ?? clip.trackID
        guard let destTrack = project.sequence.tracks.first(where: { $0.id == destTrackID }),
              !destTrack.isLocked else { return }

        let requiredTrackKind: TrackKind = (clip.kind == .audio) ? .audio : .video
        guard destTrack.kind == requiredTrackKind else { return }

        var newStart = max(0, rawStart)
        if snapEnabled {
            let snapThreshold = 12.0 / max(10.0, pixelsPerSecond)
            if abs(newStart - currentTime) < snapThreshold {
                newStart = currentTime
            } else if abs(newStart) < snapThreshold {
                newStart = 0
            }
            for other in project.sequence.clips where other.id != clipID && other.id != clip.linkedClipID {
                if abs(newStart - other.endTime) < snapThreshold {
                    newStart = other.endTime
                } else if abs((newStart + clip.duration) - other.startTime) < snapThreshold {
                    newStart = max(0, other.startTime - clip.duration)
                }
            }
        }

        let delta = newStart - clip.startTime
        project.sequence.clips[idx].startTime = newStart
        project.sequence.clips[idx].trackID = destTrackID

        if linkedSelection,
           let pid = clip.linkedClipID,
           let pIdx = project.sequence.clips.firstIndex(where: { $0.id == pid }) {
            let partnerTrackLocked = project.sequence.tracks.first(where: { $0.id == project.sequence.clips[pIdx].trackID })?.isLocked ?? false
            if !partnerTrackLocked {
                project.sequence.clips[pIdx].startTime = max(0, project.sequence.clips[pIdx].startTime + delta)
            }
        }
    }

    /// Trim clip start (In-point) relative to an initial snapshot — completely jitter-free & syncs linked V+A!
    func applyTrimStart(
        clipID: UUID,
        initialClip: TimelineClip,
        initialPartner: TimelineClip? = nil,
        deltaSeconds: Double
    ) {
        guard let idx = project.sequence.clips.firstIndex(where: { $0.id == clipID }) else { return }
        let maxShift = initialClip.duration - 0.15
        let minShift = -min(initialClip.startTime, initialClip.sourceStart / max(0.25, initialClip.speed))
        let clamped = max(minShift, min(maxShift, deltaSeconds))

        var updated = project.sequence.clips[idx]
        updated.startTime = initialClip.startTime + clamped
        updated.sourceStart = max(0, initialClip.sourceStart + clamped * initialClip.speed)
        updated.duration = initialClip.duration - clamped
        project.sequence.clips[idx] = updated

        if linkedSelection,
           let basePartner = initialPartner,
           let pIdx = project.sequence.clips.firstIndex(where: { $0.id == basePartner.id }) {
            let pMax = basePartner.duration - 0.15
            let pMin = -min(basePartner.startTime, basePartner.sourceStart / max(0.25, basePartner.speed))
            let pClamped = max(pMin, min(pMax, clamped))
            var pUpdated = project.sequence.clips[pIdx]
            pUpdated.startTime = basePartner.startTime + pClamped
            pUpdated.sourceStart = max(0, basePartner.sourceStart + pClamped * basePartner.speed)
            pUpdated.duration = basePartner.duration - pClamped
            project.sequence.clips[pIdx] = pUpdated
        }
    }

    /// Trim clip end (Out-point) relative to an initial snapshot — completely jitter-free & syncs linked V+A!
    func applyTrimEnd(
        clipID: UUID,
        initialClip: TimelineClip,
        initialPartner: TimelineClip? = nil,
        deltaSeconds: Double
    ) {
        guard let idx = project.sequence.clips.firstIndex(where: { $0.id == clipID }) else { return }
        var maxDuration = 300.0
        if let mediaID = initialClip.mediaAssetID,
           let media = project.mediaAssets.first(where: { $0.id == mediaID }),
           media.kind == .video || media.kind == .audio {
            maxDuration = max(0.15, (media.duration - initialClip.sourceStart) / max(0.25, initialClip.speed))
        }
        let newDur = max(0.15, min(maxDuration, initialClip.duration + deltaSeconds))
        let appliedDelta = newDur - initialClip.duration
        project.sequence.clips[idx].duration = newDur

        if linkedSelection,
           let basePartner = initialPartner,
           let pIdx = project.sequence.clips.firstIndex(where: { $0.id == basePartner.id }) {
            var pMax = 300.0
            if let mid = basePartner.mediaAssetID,
               let media = project.mediaAssets.first(where: { $0.id == mid }) {
                pMax = max(0.15, (media.duration - basePartner.sourceStart) / max(0.25, basePartner.speed))
            }
            project.sequence.clips[pIdx].duration = max(0.15, min(pMax, basePartner.duration + appliedDelta))
        }
    }

    func commitClipEdit(actionName: String) {
        saveAndRebuild(seekTo: currentTime)
        showToast(actionName)
    }

    func updateSelectedClip(_ transform: (inout TimelineClip) -> Void, rebuildNow: Bool = true) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        transform(&project.sequence.clips[idx])
        if rebuildNow {
            saveAndRebuild(seekTo: currentTime)
        } else {
            scheduleLiveRebuild()
        }
    }

    /// Debounced live preview update (~90ms) so dragging Motion / Lumetri sliders updates the Program Monitor in real time!
    func scheduleLiveRebuild() {
        liveRebuildTask?.cancel()
        liveRebuildTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 90_000_000)
            guard !Task.isCancelled, let self = self else { return }
            self.rebuildProgramComposition(seekTo: self.currentTime)
        }
    }

    // MARK: - Adobe Premiere Pro Keyframe Operations

    /// Local playhead time inside the currently selected clip (clamped to 0 ... clip.duration)
    func localTimeInSelectedClip() -> Double {
        guard let clip = selectedClip else { return 0.0 }
        return max(0.0, min(clip.duration, currentTime - clip.startTime))
    }

    /// Toggle the Premiere Pro Stopwatch (⏱) for a property.
    /// Turning ON enables animation and places a keyframe at the current playhead.
    /// Turning OFF disables animation and keeps the evaluated value at the playhead as the static value.
    func toggleKeyframeStopwatch(for property: KeyframeProperty) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        recordHistory("تفعيل كي فريم \(property.displayName)")
        let clip = project.sequence.clips[idx]
        let localT = max(0.0, min(clip.duration, currentTime - clip.startTime))
        var track = clip.keyframeTrack(for: property)

        if track.isEnabled {
            let staticVal = clip.evaluatedValue(for: property, at: localT)
            track.isEnabled = false
            track.keyframes.removeAll()
            project.sequence.clips[idx].keyframeTracks[property.rawValue] = track
            project.sequence.clips[idx].setBaseValue(staticVal, for: property)
            saveAndRebuild(seekTo: currentTime)
            showToast("تم مسح كي فريمات \(property.displayName)")
        } else {
            let currentVal = clip.baseValue(for: property)
            track.isEnabled = true
            track.keyframes = [KeyframePoint(localTime: localT, value: currentVal, interpolation: .easeInOut)]
            project.sequence.clips[idx].keyframeTracks[property.rawValue] = track
            saveAndRebuild(seekTo: currentTime)
            showToast("تم تفعيل الكي فريم: \(property.displayName) ◆")
        }
    }

    /// Add or remove a Keyframe Diamond (◆) at the current playhead for a property
    func toggleKeyframeAtPlayhead(for property: KeyframeProperty, interpolation: KeyframeInterpolation = .easeInOut) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        let clip = project.sequence.clips[idx]
        let localT = max(0.0, min(clip.duration, currentTime - clip.startTime))
        var track = clip.keyframeTrack(for: property)

        if !track.isEnabled {
            toggleKeyframeStopwatch(for: property)
            return
        }

        recordHistory("كي فريم \(property.displayName)")
        if let existingIdx = track.keyframes.firstIndex(where: { abs($0.localTime - localT) <= 0.06 }) {
            track.keyframes.remove(at: existingIdx)
            if track.keyframes.isEmpty {
                track.isEnabled = false
            }
            project.sequence.clips[idx].keyframeTracks[property.rawValue] = track
            saveAndRebuild(seekTo: currentTime)
            showToast("تم حذف كي فريم \(property.displayName)")
        } else {
            let evalVal = clip.evaluatedValue(for: property, at: localT)
            track.keyframes.append(KeyframePoint(localTime: localT, value: evalVal, interpolation: interpolation))
            track.keyframes.sort { $0.localTime < $1.localTime }
            project.sequence.clips[idx].keyframeTracks[property.rawValue] = track
            saveAndRebuild(seekTo: currentTime)
            showToast("تمت إضافة كي فريم \(property.displayName) ◆")
        }
    }

    /// Update a property value from a slider.
    /// If the property's Stopwatch is ON, auto-updates or auto-adds a keyframe at the current playhead (Premiere auto-keyframe!).
    func setAnimatedPropertyValue(
        _ value: Double,
        for property: KeyframeProperty,
        interpolation: KeyframeInterpolation = .easeInOut,
        commit: Bool
    ) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        let clip = project.sequence.clips[idx]
        let localT = max(0.0, min(clip.duration, currentTime - clip.startTime))
        var track = clip.keyframeTrack(for: property)

        if track.isEnabled {
            if let existingIdx = track.keyframes.firstIndex(where: { abs($0.localTime - localT) <= 0.06 }) {
                track.keyframes[existingIdx].value = value
            } else {
                track.keyframes.append(KeyframePoint(localTime: localT, value: value, interpolation: interpolation))
                track.keyframes.sort { $0.localTime < $1.localTime }
            }
            project.sequence.clips[idx].keyframeTracks[property.rawValue] = track
        } else {
            project.sequence.clips[idx].setBaseValue(value, for: property)
        }

        if commit {
            saveAndRebuild(seekTo: currentTime)
        } else {
            scheduleLiveRebuild()
        }
    }

    func setKeyframeInterpolation(_ interpolation: KeyframeInterpolation, for property: KeyframeProperty) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        var track = project.sequence.clips[idx].keyframeTrack(for: property)
        guard track.isEnabled, !track.keyframes.isEmpty else { return }
        let localT = localTimeInSelectedClip()
        if let existingIdx = track.keyframes.firstIndex(where: { abs($0.localTime - localT) <= 0.06 }) {
            track.keyframes[existingIdx].interpolation = interpolation
        } else {
            for i in track.keyframes.indices {
                track.keyframes[i].interpolation = interpolation
            }
        }
        project.sequence.clips[idx].keyframeTracks[property.rawValue] = track
        saveAndRebuild(seekTo: currentTime)
        showToast("نوع الحركة: \(interpolation.arabicName)")
    }

    func jumpToPreviousKeyframe(for property: KeyframeProperty) {
        guard let clip = selectedClip else { return }
        let localT = currentTime - clip.startTime
        let track = clip.keyframeTrack(for: property)
        if let prev = track.sortedKeyframes.last(where: { $0.localTime < localT - 0.04 }) {
            seekProgram(to: clip.startTime + prev.localTime)
        }
    }

    func jumpToNextKeyframe(for property: KeyframeProperty) {
        guard let clip = selectedClip else { return }
        let localT = currentTime - clip.startTime
        let track = clip.keyframeTrack(for: property)
        if let next = track.sortedKeyframes.first(where: { $0.localTime > localT + 0.04 }) {
            seekProgram(to: clip.startTime + next.localTime)
        }
    }

    enum KeyframePresetKind: String, CaseIterable, Identifiable {
        case zoomIn = "تكبير تدريجي"
        case zoomOut = "تصغير تدريجي"
        case fadeInOut = "تلاشي دخول وخروج"
        case slideInLeft = "دخول من اليسار"
        case spin360 = "دوران 360°"
        case clearAll = "مسح كل الكي فريمات"

        var id: String { rawValue }
    }

    func applyKeyframePreset(_ preset: KeyframePresetKind) {
        guard let id = selectedClipID,
              let idx = project.sequence.clips.firstIndex(where: { $0.id == id }) else { return }
        let clip = project.sequence.clips[idx]
        let dur = max(0.4, clip.duration)
        recordHistory("قالب: \(preset.rawValue)")

        switch preset {
        case .zoomIn:
            project.sequence.clips[idx].keyframeTracks[KeyframeProperty.scale.rawValue] = KeyframeTrack(
                isEnabled: true,
                keyframes: [
                    KeyframePoint(localTime: 0.0, value: 100.0, interpolation: .easeInOut),
                    KeyframePoint(localTime: dur, value: 130.0, interpolation: .easeInOut)
                ]
            )
        case .zoomOut:
            project.sequence.clips[idx].keyframeTracks[KeyframeProperty.scale.rawValue] = KeyframeTrack(
                isEnabled: true,
                keyframes: [
                    KeyframePoint(localTime: 0.0, value: 130.0, interpolation: .easeInOut),
                    KeyframePoint(localTime: dur, value: 100.0, interpolation: .easeInOut)
                ]
            )
        case .fadeInOut:
            let fade = min(0.75, dur * 0.3)
            project.sequence.clips[idx].keyframeTracks[KeyframeProperty.opacity.rawValue] = KeyframeTrack(
                isEnabled: true,
                keyframes: [
                    KeyframePoint(localTime: 0.0, value: 0.0, interpolation: .easeOut),
                    KeyframePoint(localTime: fade, value: 100.0, interpolation: .linear),
                    KeyframePoint(localTime: max(fade + 0.05, dur - fade), value: 100.0, interpolation: .easeIn),
                    KeyframePoint(localTime: dur, value: 0.0, interpolation: .easeIn)
                ]
            )
        case .slideInLeft:
            let slideDur = min(0.8, dur * 0.4)
            project.sequence.clips[idx].keyframeTracks[KeyframeProperty.positionX.rawValue] = KeyframeTrack(
                isEnabled: true,
                keyframes: [
                    KeyframePoint(localTime: 0.0, value: -1.0, interpolation: .easeOut),
                    KeyframePoint(localTime: slideDur, value: 0.0, interpolation: .easeOut)
                ]
            )
        case .spin360:
            project.sequence.clips[idx].keyframeTracks[KeyframeProperty.rotation.rawValue] = KeyframeTrack(
                isEnabled: true,
                keyframes: [
                    KeyframePoint(localTime: 0.0, value: 0.0, interpolation: .easeInOut),
                    KeyframePoint(localTime: min(1.5, dur), value: 360.0, interpolation: .easeInOut)
                ]
            )
        case .clearAll:
            project.sequence.clips[idx].keyframeTracks.removeAll()
        }

        saveAndRebuild(seekTo: clip.startTime)
        showToast("تم تطبيق: \(preset.rawValue)")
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
        recordHistory("إضافة علامة")
        let count = project.sequence.markers.count + 1
        let marker = TimelineMarker(
            time: currentTime,
            name: name ?? "علامة \(count)"
        )
        project.sequence.markers.append(marker)
        saveProject()
        showToast("تمت إضافة \(marker.name) عند \(TimecodeFormatter.format(seconds: currentTime))")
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
                            displayName: "تعليق صوتي \(self.project.mediaAssets.count + 1)"
                        )
                        self.recordHistory("تسجيل تعليق صوتي")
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
                        self.showToast("تمت إضافة التعليق الصوتي للتايملاين")
                    } catch {
                        self.showToast("خطأ بالتسجيل: \(error.localizedDescription)")
                    }
                }
            }
        } else {
            if voiceoverRecorder.startRecording() {
                showToast("جاري تسجيل التعليق الصوتي...")
            } else {
                showToast("يرجى السماح بصلاحية الميكروفون")
            }
        }
    }

    // MARK: - Program Playback & Composition Rebuild
    func saveAndRebuild(seekTo targetTime: Double? = nil) {
        liveRebuildTask?.cancel()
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

        if project.sequence.clips.isEmpty {
            programPlayer.replaceCurrentItem(with: nil)
            currentTime = 0.0
            isPlaying = false
            return
        }

        let built = CompositionBuilder.build(project: project)
        let playerItem = AVPlayerItem(asset: built.composition)
        playerItem.videoComposition = built.videoComposition
        playerItem.audioMix = built.audioMix

        programPlayer.replaceCurrentItem(with: playerItem)
        attachEndObserver(for: playerItem)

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

    private func attachEndObserver(for item: AVPlayerItem) {
        if let existing = endObserver {
            NotificationCenter.default.removeObserver(existing)
            endObserver = nil
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.isPlaying = false
                self.leftMeterLevel = 0
                self.rightMeterLevel = 0
            }
        }
    }

    func toggleProgramPlayback() {
        guard !project.sequence.clips.isEmpty else {
            showToast("أضف فيديو إلى التايملاين أولاً")
            return
        }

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
            if programPlayer.currentItem == nil {
                rebuildProgramComposition(seekTo: currentTime)
            }
            let trueEnd = max(0.1, project.sequence.actualDuration)
            if currentTime >= trueEnd - 0.08 {
                seekProgram(to: 0.0)
            }
            programPlayer.play()
            isPlaying = true
        }
    }

    func seekProgram(to seconds: Double) {
        let maxTime = max(project.sequence.actualDuration, 0.1)
        let clamped = max(0, min(seconds, maxTime))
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
        guard let item = programPlayer.currentItem else {
            showToast("لا يوجد إطار لحفظه")
            return
        }
        let gen = AVAssetImageGenerator(asset: item.asset)
        gen.appliesPreferredTrackTransform = true
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        let t = CMTime(seconds: currentTime, preferredTimescale: 600)
        gen.generateCGImageAsynchronously(for: t) { cgImg, _, _ in
            Task { @MainActor in
                if let cgImg = cgImg {
                    let uiImg = UIImage(cgImage: cgImg)
                    UIImageWriteToSavedPhotosAlbum(uiImg, nil, nil, nil)
                    self.showToast("تم حفظ لقطة الإطار في الصور")
                } else {
                    self.showToast("تعذر التقاط الإطار")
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
                    let trueEnd = max(0.1, self.project.sequence.actualDuration)
                    if sec >= trueEnd - 0.03 {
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
