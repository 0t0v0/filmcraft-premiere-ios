import SwiftUI

/// Authentic Adobe Premiere Pro Multi-Track Sequence Timeline:
/// V3/V2/V1 Video Tracks + A1/A2/A3 Audio Tracks, Target/Lock/Eye/Mute/Solo/Mic headers,
/// SMPTE Timecode Ruler, Blue Pentagon Playhead, Draggable/Trimmable/Razor-Splittable Clips,
/// Thumbnail Previews & Audio Waveforms.
struct TimelineView: View {
    @EnvironmentObject var store: EditorStore

    private let headerWidth: CGFloat = 104
    private let rulerHeight: CGFloat = 24
    private let trackHeight: CGFloat = 34

    var body: some View {
        PremierePanelContainer(
            isFocused: store.focusedPanel == .timeline,
            onFocus: { store.focusedPanel = .timeline }
        ) {
            timelineHeaderBar
        } content: {
            GeometryReader { geo in
                let totalTimelineSeconds = max(store.project.sequence.duration + 12.0, 25.0)
                let contentWidth = max(geo.size.width - headerWidth, CGFloat(totalTimelineSeconds * store.pixelsPerSecond))

                VStack(spacing: 0) {
                    // Main Scrollable Vertical Track Area + Horizontally Scrollable Lanes
                    ScrollView(.vertical, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 0) {
                            // Fixed Left Track Headers Column
                            VStack(spacing: 0) {
                                // Top-left corner under ruler showing cyan SMPTE timecode
                                ZStack {
                                    PremiereTheme.headerBackground
                                    Text(TimecodeFormatter.format(seconds: store.currentTime, fps: store.project.sequence.fps))
                                        .font(PremiereTheme.timecodeSmallFont)
                                        .foregroundColor(PremiereTheme.timecodeCyan)
                                }
                                .frame(width: headerWidth, height: rulerHeight)
                                .overlay(
                                    Rectangle().fill(PremiereTheme.divider).frame(height: 1),
                                    alignment: .bottom
                                )

                                // Video Track Headers (V3 -> V2 -> V1)
                                ForEach(store.project.sequence.videoTracksDescending) { track in
                                    videoTrackHeader(track)
                                }

                                // Classic Premiere Center Video/Audio Split Bar
                                Rectangle()
                                    .fill(PremiereTheme.chromeBackground)
                                    .frame(width: headerWidth, height: 4)

                                // Audio Track Headers (A1 -> A2 -> A3)
                                ForEach(store.project.sequence.audioTracksAscending) { track in
                                    audioTrackHeader(track)
                                }
                            }
                            .frame(width: headerWidth)
                            .overlay(
                                Rectangle().fill(PremiereTheme.divider).frame(width: 1),
                                alignment: .trailing
                            )

                            // Horizontally Scrollable Ruler + Track Lanes + Playhead
                            ScrollView(.horizontal, showsIndicators: true) {
                                ZStack(alignment: .topLeading) {
                                    VStack(spacing: 0) {
                                        // Timecode Ruler
                                        timelineRuler(width: contentWidth, totalSeconds: totalTimelineSeconds)

                                        // Video Track Lanes
                                        ForEach(store.project.sequence.videoTracksDescending) { track in
                                            trackLane(track: track, width: contentWidth)
                                        }

                                        // Center Divider
                                        Rectangle()
                                            .fill(PremiereTheme.chromeBackground)
                                            .frame(width: contentWidth, height: 4)

                                        // Audio Track Lanes
                                        ForEach(store.project.sequence.audioTracksAscending) { track in
                                            trackLane(track: track, width: contentWidth)
                                        }
                                    }

                                    // Premiere Pro Blue Pentagon Playhead + Vertical Line
                                    playheadOverlay(totalHeight: rulerHeight + CGFloat(store.project.sequence.tracks.count) * trackHeight + 4)
                                }
                                .frame(width: contentWidth, alignment: .topLeading)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Timeline Header Bar
    private var timelineHeaderBar: some View {
        HStack(spacing: 6) {
            PremiereTabItem(title: store.project.sequence.name, isActive: true) {
                store.focusedPanel = .timeline
            }

            // Snap Magnet Toggle
            Button {
                store.snapEnabled.toggle()
                store.showToast(store.snapEnabled ? "Snap Enabled (S)" : "Snap Disabled")
            } label: {
                Image(systemName: "magnet")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(store.snapEnabled ? PremiereTheme.premiereBlueLight : PremiereTheme.textMuted)
                    .frame(width: 22, height: 20)
                    .background(store.snapEnabled ? PremiereTheme.premiereBlue.opacity(0.18) : Color.clear)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            // Linked Selection Toggle
            Button {
                store.linkedSelection.toggle()
            } label: {
                Image(systemName: "link")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(store.linkedSelection ? PremiereTheme.premiereBlueLight : PremiereTheme.textMuted)
                    .frame(width: 22, height: 20)
            }
            .buttonStyle(.plain)

            // Quick Selected Clip Actions
            if let clip = store.selectedClip {
                Divider().frame(height: 14).background(PremiereTheme.subtleStroke)

                Button {
                    store.razorSplitAtPlayhead()
                } label: {
                    Image(systemName: "scissors")
                        .font(.system(size: 10.5))
                        .foregroundColor(PremiereTheme.textPrimary)
                }
                .buttonStyle(.plain)

                Button {
                    store.duplicateSelectedClip()
                } label: {
                    Image(systemName: "plus.square.on.square")
                        .font(.system(size: 10.5))
                        .foregroundColor(PremiereTheme.textPrimary)
                }
                .buttonStyle(.plain)

                Menu {
                    ForEach(ClipLabelColor.allCases) { color in
                        Button(color.rawValue) {
                            store.updateSelectedClip({ $0.labelColor = color }, rebuildNow: false)
                            store.saveProject()
                        }
                    }
                } label: {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(clip.labelColor.bodyColor)
                        .frame(width: 12, height: 12)
                        .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.white.opacity(0.5), lineWidth: 0.7))
                }

                Button {
                    store.deleteSelectedClip(ripple: true)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5))
                        .foregroundColor(PremiereTheme.recordRed)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            // Timeline Zoom Control
            HStack(spacing: 4) {
                Button {
                    store.pixelsPerSecond = max(16, store.pixelsPerSecond - 12)
                } label: {
                    Image(systemName: "minus.magnifyingglass")
                        .font(.system(size: 10))
                        .foregroundColor(PremiereTheme.textSecondary)
                }
                .buttonStyle(.plain)

                Slider(value: $store.pixelsPerSecond, in: 16...160)
                    .tint(PremiereTheme.premiereBlue)
                    .frame(width: 58)

                Button {
                    store.pixelsPerSecond = min(160, store.pixelsPerSecond + 12)
                } label: {
                    Image(systemName: "plus.magnifyingglass")
                        .font(.system(size: 10))
                        .foregroundColor(PremiereTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.trailing, 6)
        }
    }

    // MARK: - Track Headers
    private func videoTrackHeader(_ track: TimelineTrack) -> some View {
        HStack(spacing: 4) {
            // Lock button
            Button {
                store.updateTrack(track.id) { $0.isLocked.toggle() }
            } label: {
                Image(systemName: track.isLocked ? "lock.fill" : "lock.open")
                    .font(.system(size: 9))
                    .foregroundColor(track.isLocked ? PremiereTheme.premiereBlueLight : PremiereTheme.textMuted)
                    .frame(width: 16)
            }
            .buttonStyle(.plain)

            // Target Track Badge (e.g., V1)
            Button {
                store.setTargetTrack(track.id)
            } label: {
                Text(track.name)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(track.isTargeted ? .white : PremiereTheme.textSecondary)
                    .frame(width: 24, height: 18)
                    .background(track.isTargeted ? PremiereTheme.premiereBlue : PremiereTheme.panelElevated)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            Spacer()

            // Visibility Eye Toggle
            Button {
                store.updateTrack(track.id) { $0.isVisible.toggle() }
            } label: {
                Image(systemName: track.isVisible ? "eye.fill" : "eye.slash")
                    .font(.system(size: 10))
                    .foregroundColor(track.isVisible ? PremiereTheme.textSecondary : PremiereTheme.textMuted)
                    .frame(width: 20)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .frame(width: headerWidth, height: trackHeight)
        .background(PremiereTheme.headerBackground)
        .overlay(
            Rectangle().fill(PremiereTheme.divider).frame(height: 1),
            alignment: .bottom
        )
    }

    private func audioTrackHeader(_ track: TimelineTrack) -> some View {
        HStack(spacing: 3) {
            Button {
                store.updateTrack(track.id) { $0.isLocked.toggle() }
            } label: {
                Image(systemName: track.isLocked ? "lock.fill" : "lock.open")
                    .font(.system(size: 8.5))
                    .foregroundColor(track.isLocked ? PremiereTheme.premiereBlueLight : PremiereTheme.textMuted)
                    .frame(width: 14)
            }
            .buttonStyle(.plain)

            Button {
                store.setTargetTrack(track.id)
            } label: {
                Text(track.name)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(track.isTargeted ? .white : PremiereTheme.textSecondary)
                    .frame(width: 22, height: 18)
                    .background(track.isTargeted ? PremiereTheme.premiereBlue : PremiereTheme.panelElevated)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            // Mute M
            Button {
                store.updateTrack(track.id) { $0.isMuted.toggle() }
            } label: {
                Text("M")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(track.isMuted ? .black : PremiereTheme.textSecondary)
                    .frame(width: 16, height: 16)
                    .background(track.isMuted ? PremiereTheme.muteGreen : PremiereTheme.panelElevated)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            // Solo S
            Button {
                store.updateTrack(track.id) { $0.isSolo.toggle() }
            } label: {
                Text("S")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(track.isSolo ? .black : PremiereTheme.textSecondary)
                    .frame(width: 16, height: 16)
                    .background(track.isSolo ? PremiereTheme.soloAmber : PremiereTheme.panelElevated)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            // Voiceover Mic Record
            Button {
                store.toggleVoiceoverRecording(on: track.id)
            } label: {
                Image(systemName: store.voiceoverRecorder.isRecording ? "stop.circle.fill" : "mic.fill")
                    .font(.system(size: 9.5))
                    .foregroundColor(store.voiceoverRecorder.isRecording ? PremiereTheme.recordRed : PremiereTheme.textSecondary)
                    .frame(width: 16)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .frame(width: headerWidth, height: trackHeight)
        .background(PremiereTheme.headerBackground)
        .overlay(
            Rectangle().fill(PremiereTheme.divider).frame(height: 1),
            alignment: .bottom
        )
    }

    // MARK: - Timecode Ruler
    private func timelineRuler(width: CGFloat, totalSeconds: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, size in
                let pps = store.pixelsPerSecond
                let stepSeconds: Double = pps < 30 ? 5.0 : (pps < 65 ? 2.0 : 1.0)

                // Yellow Premiere work-area render bar along top
                if !store.project.sequence.clips.isEmpty {
                    let barW = CGFloat(store.project.sequence.duration * pps)
                    ctx.fill(
                        Path(CGRect(x: 0, y: 0, width: barW, height: 2.5)),
                        with: .color(PremiereTheme.renderYellow)
                    )
                }

                var t: Double = 0
                while t <= totalSeconds {
                    let x = CGFloat(t * pps)
                    var tick = Path()
                    tick.move(to: CGPoint(x: x, y: size.height - 7))
                    tick.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(tick, with: .color(PremiereTheme.textMuted), lineWidth: 1)

                    let label = TimecodeFormatter.format(seconds: t, fps: store.project.sequence.fps)
                    ctx.draw(
                        Text(label)
                            .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                            .foregroundColor(PremiereTheme.textSecondary),
                        at: CGPoint(x: x + 28, y: 10)
                    )

                    // Minor sub-ticks
                    let subStep = stepSeconds / 4.0
                    for sub in 1..<4 {
                        let sx = CGFloat((t + Double(sub) * subStep) * pps)
                        var sTick = Path()
                        sTick.move(to: CGPoint(x: sx, y: size.height - 4))
                        sTick.addLine(to: CGPoint(x: sx, y: size.height))
                        ctx.stroke(sTick, with: .color(PremiereTheme.textMuted.opacity(0.45)), lineWidth: 0.7)
                    }
                    t += stepSeconds
                }
            }

            // Sequence Markers on Ruler
            ForEach(store.project.sequence.markers) { marker in
                let mx = CGFloat(marker.time * store.pixelsPerSecond)
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 9))
                    .foregroundColor(PremiereTheme.markerGreen)
                    .offset(x: mx - 4, y: 12)
                    .onTapGesture {
                        store.seekProgram(to: marker.time)
                    }
            }
        }
        .frame(width: width, height: rulerHeight)
        .background(PremiereTheme.headerBackground)
        .overlay(
            Rectangle().fill(PremiereTheme.divider).frame(height: 1),
            alignment: .bottom
        )
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { val in
                    let t = max(0, Double(val.location.x) / store.pixelsPerSecond)
                    store.seekProgram(to: t)
                }
        )
    }

    // MARK: - Track Lane & Clips
    private func trackLane(track: TimelineTrack, width: CGFloat) -> some View {
        let clips = store.project.sequence.clips.filter { $0.trackID == track.id }
        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(track.index % 2 == 0 ? PremiereTheme.trackAltBackground : PremiereTheme.trackBackground)
                .frame(width: width, height: trackHeight)
                .overlay(
                    Rectangle().fill(PremiereTheme.divider).frame(height: 1),
                    alignment: .bottom
                )

            ForEach(clips) { clip in
                TimelineClipBlockView(
                    clip: clip,
                    trackHeight: trackHeight,
                    pixelsPerSecond: store.pixelsPerSecond,
                    isSelected: store.selectedClipID == clip.id
                )
            }
        }
        .frame(width: width, height: trackHeight, alignment: .leading)
    }

    // MARK: - Premiere Pro Blue Playhead
    private func playheadOverlay(totalHeight: CGFloat) -> some View {
        let x = CGFloat(store.currentTime * store.pixelsPerSecond)
        return ZStack(alignment: .top) {
            // Vertical 1.5pt line
            Rectangle()
                .fill(PremiereTheme.premiereBlue)
                .frame(width: 1.5, height: totalHeight)

            // Classic Blue Pentagon Shield Cap
            PremierePlayheadCap()
                .fill(PremiereTheme.premiereBlue)
                .frame(width: 12, height: 12)
        }
        .offset(x: x - 6)
        .allowsHitTesting(false)
    }
}

struct PremierePlayheadCap: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        p.closeSubpath()
        return p
    }
}

/// Interactive Timeline Clip Block with:
/// - Premiere Label Header + `fx` badge + Thumbnail / Waveform body
/// - Drag to reposition horizontally
/// - Razor Tool (C) tap-to-split at exact tapped timestamp
/// - Left & Right Trim Handles when selected
struct TimelineClipBlockView: View {
    @EnvironmentObject var store: EditorStore
    let clip: TimelineClip
    let trackHeight: CGFloat
    let pixelsPerSecond: Double
    let isSelected: Bool

    @State private var dragStartInitialTime: Double? = nil
    @State private var trimAccumulator: Double = 0

    var body: some View {
        let width = max(24, CGFloat(clip.duration * pixelsPerSecond))
        let xOffset = CGFloat(clip.startTime * pixelsPerSecond)

        ZStack(alignment: .leading) {
            // Clip Body Background
            VStack(spacing: 0) {
                // Premiere Top Label Strip
                HStack(spacing: 3) {
                    if !clip.lumetri.isDefault || !clip.motion.isDefault {
                        Text("fx")
                            .font(.system(size: 7.5, weight: .bold, design: .serif))
                            .foregroundColor(.black)
                            .padding(.horizontal, 2)
                            .background(PremiereTheme.renderYellow)
                            .cornerRadius(1)
                    }
                    Text(clip.name)
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundColor(isSelected ? .black : .white)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if abs(clip.speed - 1.0) > 0.02 {
                        Text("\(Int(clip.speed * 100))%")
                            .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                            .foregroundColor(isSelected ? .black.opacity(0.7) : .white.opacity(0.85))
                    }
                }
                .padding(.horizontal, 4)
                .frame(height: 12)
                .background(isSelected ? Color(hex: 0xD8E6F7) : clip.labelColor.headerColor)

                // Lower Clip Visual (Thumbnail or Audio Waveform or Graphic Badge)
                ZStack(alignment: .leading) {
                    (isSelected ? clip.labelColor.bodyColor.opacity(0.85) : clip.labelColor.bodyColor)

                    if let mediaID = clip.mediaAssetID,
                       clip.kind == .audio,
                       let samples = store.waveforms[mediaID],
                       !samples.isEmpty {
                        WaveformMiniView(samples: samples)
                    } else if let mediaID = clip.mediaAssetID,
                              let thumb = store.thumbnails[mediaID] {
                        HStack(spacing: 1) {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                                .frame(width: min(32, width - 4), height: trackHeight - 14)
                                .clipped()
                                .opacity(0.85)
                            Spacer(minLength: 0)
                        }
                    } else if clip.kind == .graphic {
                        HStack(spacing: 3) {
                            Image(systemName: "textformat")
                                .font(.system(size: 9))
                            Text(clip.graphic?.text ?? "Graphic")
                                .font(.system(size: 8))
                                .lineLimit(1)
                        }
                        .foregroundColor(.white.opacity(0.9))
                        .padding(.horizontal, 4)
                    }

                    // Transition Corner Triangles
                    if clip.transitionIn != .none {
                        HStack {
                            Rectangle()
                                .fill(Color.white.opacity(0.45))
                                .frame(width: 6)
                            Spacer()
                        }
                    }
                    if clip.transitionOut != .none {
                        HStack {
                            Spacer()
                            Rectangle()
                                .fill(Color.white.opacity(0.45))
                                .frame(width: 6)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: width, height: trackHeight - 3)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .stroke(isSelected ? Color.white : Color.black.opacity(0.65), lineWidth: isSelected ? 1.5 : 1)
            )
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { location in
                store.focusedPanel = .timeline
                store.selectedClipID = clip.id
                if store.activeTool == .razor {
                    let tapSeconds = clip.startTime + Double(location.x) / pixelsPerSecond
                    store.razorSplitClip(clip.id, at: tapSeconds)
                }
            }
            .gesture(
                DragGesture()
                    .onChanged { value in
                        guard store.activeTool != .razor else { return }
                        if dragStartInitialTime == nil {
                            dragStartInitialTime = clip.startTime
                            store.selectedClipID = clip.id
                        }
                        let deltaSec = Double(value.translation.width) / pixelsPerSecond
                        let newStart = (dragStartInitialTime ?? clip.startTime) + deltaSec
                        store.moveClip(clip.id, toNewStart: newStart)
                    }
                    .onEnded { _ in
                        if dragStartInitialTime != nil {
                            dragStartInitialTime = nil
                            store.commitClipEdit(actionName: "Moved \(clip.name)")
                        }
                    }
            )
            .contextMenu {
                Button {
                    store.selectedClipID = clip.id
                    store.razorSplitAtPlayhead()
                } label: {
                    Label("Razor Split at Playhead", systemImage: "scissors")
                }
                Button {
                    store.selectedClipID = clip.id
                    store.duplicateSelectedClip()
                } label: {
                    Label("Duplicate Clip", systemImage: "plus.square.on.square")
                }
                Button {
                    store.selectedClipID = clip.id
                    store.updateSelectedClip { $0.isMuted.toggle() }
                } label: {
                    Label(clip.isMuted ? "Unmute Clip" : "Mute Clip", systemImage: clip.isMuted ? "speaker.wave.2" : "speaker.slash")
                }
                Divider()
                Button(role: .destructive) {
                    store.selectedClipID = clip.id
                    store.deleteSelectedClip(ripple: true)
                } label: {
                    Label("Ripple Delete", systemImage: "trash")
                }
                Button(role: .destructive) {
                    store.selectedClipID = clip.id
                    store.deleteSelectedClip(ripple: false)
                } label: {
                    Label("Delete (Leave Gap)", systemImage: "delete.left")
                }
            }

            // Left & Right Trim Handles on Selected Clip
            if isSelected && width > 32 {
                HStack {
                    trimHandle(isLeft: true)
                    Spacer()
                    trimHandle(isLeft: false)
                }
                .frame(width: width, height: trackHeight - 3)
            }
        }
        .offset(x: xOffset)
    }

    private func trimHandle(isLeft: Bool) -> some View {
        Rectangle()
            .fill(PremiereTheme.premiereBlueLight.opacity(0.9))
            .frame(width: 7, height: trackHeight - 3)
            .gesture(
                DragGesture()
                    .onChanged { val in
                        let delta = Double(val.translation.width) / pixelsPerSecond
                        let step = delta - trimAccumulator
                        if abs(step) >= 0.04 {
                            if isLeft {
                                store.trimClipStart(clip.id, deltaSeconds: step)
                            } else {
                                store.trimClipEnd(clip.id, deltaSeconds: step)
                            }
                            trimAccumulator = delta
                        }
                    }
                    .onEnded { _ in
                        trimAccumulator = 0
                        store.commitClipEdit(actionName: isLeft ? "Trimmed In" : "Trimmed Out")
                    }
            )
    }
}

struct WaveformMiniView: View {
    let samples: [Float]

    var body: some View {
        Canvas { ctx, size in
            let count = samples.count
            guard count > 0 else { return }
            let barW = size.width / CGFloat(count)
            for i in 0..<count {
                let amp = CGFloat(samples[i])
                let h = max(2, amp * size.height * 0.85)
                let rect = CGRect(x: CGFloat(i) * barW, y: size.height - h, width: max(1, barW - 0.8), height: h)
                ctx.fill(Path(rect), with: .color(Color.white.opacity(0.45)))
            }
        }
    }
}
