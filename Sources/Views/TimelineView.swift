import SwiftUI

/// Authentic Adobe Premiere Pro Multi-Track Sequence Timeline:
/// - Jitter-free clip dragging (horizontally across time + vertically across tracks V1-V3 / A1-A3)
/// - Wide 24pt touch targets for Left/Right Trim Handles using named coordinate space
/// - 1-tap "+ Media" button directly in Timeline header
/// - 1-tap Split, Trim Start (Q), Trim End (W), FX, Color, Duplicate, Ripple Delete
struct TimelineView: View {
    @EnvironmentObject var store: EditorStore
    @Binding var showLeftDock: Bool
    @Binding var showInspector: Bool

    @State private var showPhotosPicker = false
    @State private var showFilesPicker = false

    private let headerWidth: CGFloat = 96
    private let rulerHeight: CGFloat = 24
    private let trackHeight: CGFloat = 38

    var body: some View {
        PremierePanelContainer(
            isFocused: store.focusedPanel == .timeline,
            onFocus: { store.focusedPanel = .timeline }
        ) {
            timelineHeaderBar
        } content: {
            GeometryReader { geo in
                let totalTimelineSeconds = store.project.sequence.displayDuration
                let contentWidth = max(geo.size.width - headerWidth, CGFloat(totalTimelineSeconds * store.pixelsPerSecond))

                ScrollView(.vertical, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 0) {
                        // Fixed Left Track Headers Column
                        VStack(spacing: 0) {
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

                            ForEach(store.project.sequence.videoTracksDescending) { track in
                                videoTrackHeader(track)
                            }

                            Rectangle()
                                .fill(PremiereTheme.chromeBackground)
                                .frame(width: headerWidth, height: 4)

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
                                    timelineRuler(width: contentWidth, totalSeconds: totalTimelineSeconds)

                                    ForEach(store.project.sequence.videoTracksDescending) { track in
                                        trackLane(track: track, width: contentWidth)
                                    }

                                    Rectangle()
                                        .fill(PremiereTheme.chromeBackground)
                                        .frame(width: contentWidth, height: 4)

                                    ForEach(store.project.sequence.audioTracksAscending) { track in
                                        trackLane(track: track, width: contentWidth)
                                    }
                                }

                                // Empty-timeline helpful tap-to-add hint
                                if store.project.sequence.clips.isEmpty {
                                    Button {
                                        showPhotosPicker = true
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "plus.circle.fill")
                                                .foregroundColor(PremiereTheme.premiereBlueLight)
                                            Text("اضغط لإضافة فيديو أو صورة إلى التايملاين")
                                                .font(.system(size: 10.5, weight: .semibold))
                                                .foregroundColor(PremiereTheme.textPrimary)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(PremiereTheme.headerBackground.opacity(0.92))
                                        .cornerRadius(4)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 4)
                                                .stroke(PremiereTheme.premiereBlue.opacity(0.7), lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .offset(x: 16, y: rulerHeight + trackHeight * 2 + 4)
                                }

                                playheadOverlay(totalHeight: rulerHeight + CGFloat(store.project.sequence.tracks.count) * trackHeight + 4)
                            }
                            .frame(width: contentWidth, alignment: .topLeading)
                            .coordinateSpace(name: "timelineCanvas")
                        }
                        .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
        }
        .sheet(isPresented: $showPhotosPicker) {
            MediaPhotosPicker(
                onStartLoading: { count in
                    store.beginImporting(count: count)
                },
                onPicked: { urls in
                    store.importMedia(from: urls, autoAddToTimeline: true)
                }
            )
        }
        .sheet(isPresented: $showFilesPicker) {
            MediaDocumentPicker(
                onStartLoading: { count in
                    store.beginImporting(count: count)
                },
                onPicked: { urls in
                    store.importMedia(from: urls, autoAddToTimeline: true)
                }
            )
        }
    }

    // MARK: - Timeline Header Bar (with 1-Tap Add Media & Premiere Clip Controls)
    private var timelineHeaderBar: some View {
        HStack(spacing: 5) {
            PremiereTabItem(title: store.project.sequence.name, isActive: true) {
                store.focusedPanel = .timeline
            }

            // Direct 1-Tap Add Media Menu right inside Timeline!
            Menu {
                Button {
                    showPhotosPicker = true
                } label: {
                    Label("إضافة فيديو / صورة من الصور", systemImage: "photo.on.rectangle.angled")
                }
                Button {
                    showFilesPicker = true
                } label: {
                    Label("إضافة فيديو / صوت من الملفات", systemImage: "folder")
                }
                Divider()
                Button {
                    store.addGraphicTitleAtPlayhead()
                    showInspector = true
                } label: {
                    Label("إضافة عنوان / نص", systemImage: "textformat")
                }
                Button {
                    store.createSampleBarsAndTone()
                } label: {
                    Label("إضافة ألوان اختبار HD", systemImage: "rectangle.split.3x1.fill")
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "plus")
                        .font(.system(size: 9.5, weight: .bold))
                    Text("وسائط")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(PremiereTheme.premiereBlue)
                .cornerRadius(3)
            }

            // Snap Magnet Toggle
            Button {
                store.snapEnabled.toggle()
                store.showToast(store.snapEnabled ? "تم تفعيل الالتقاط المغناطيسي (S)" : "تم إيقاف الالتقاط")
            } label: {
                Image(systemName: "magnet")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(store.snapEnabled ? PremiereTheme.premiereBlueLight : PremiereTheme.textMuted)
                    .frame(width: 20, height: 20)
                    .background(store.snapEnabled ? PremiereTheme.premiereBlue.opacity(0.18) : Color.clear)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            // Linked Selection Toggle (Authentic Premiere Pro V+A Link Button)
            Button {
                store.linkedSelection.toggle()
                store.showToast(store.linkedSelection ? "ربط الفيديو والصوت مفعّل (V+A)" : "تم إيقاف الربط (تعديل مستقل)")
            } label: {
                Image(systemName: "link")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(store.linkedSelection ? PremiereTheme.premiereBlueLight : PremiereTheme.textMuted)
                    .frame(width: 20, height: 20)
                    .background(store.linkedSelection ? PremiereTheme.premiereBlue.opacity(0.18) : Color.clear)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            // Quick Selected Clip Edit Controls
            if let clip = store.selectedClip {
                Divider().frame(height: 14).background(PremiereTheme.subtleStroke)

                // Always-visible primary actions: Split + Red Delete right up front!
                clipToolbarBtn(icon: "scissors", label: "قص") {
                    store.razorSplitAtPlayhead()
                }

                Button {
                    store.deleteSelectedClip(ripple: true)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 9.5, weight: .bold))
                        Text("حذف")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(PremiereTheme.recordRed)
                    .cornerRadius(3)
                }
                .buttonStyle(.plain)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        // Unlink Video & Audio (Premiere Pro Unlink)
                        if clip.linkedClipID != nil {
                            clipToolbarBtn(icon: "link.badge.plus", label: "فك الربط") {
                                store.unlinkSelectedClip()
                            }
                        }

                        // Trim Start to Playhead (Q)
                        clipToolbarBtn(icon: "arrow.right.to.line.compact", label: "بداية") {
                            store.trimSelectedClipStartToPlayhead()
                        }

                        // Trim End to Playhead (W)
                        clipToolbarBtn(icon: "arrow.left.to.line.compact", label: "نهاية") {
                            store.trimSelectedClipEndToPlayhead()
                        }

                        // Jump to Effect Controls & Keyframes (◆ KF)
                        clipToolbarBtn(icon: "diamond.fill", label: "كي فريم") {
                            showLeftDock = true
                            store.topLeftTab = .effectControls
                            store.focusedPanel = .source
                        }

                        // Jump to Lumetri Color
                        if clip.kind != .audio {
                            clipToolbarBtn(icon: "paintpalette", label: "ألوان") {
                                store.rightInspectorTab = .lumetriColor
                                showInspector = true
                                store.focusedPanel = .inspector
                            }
                        }

                        // Duplicate
                        clipToolbarBtn(icon: "plus.square.on.square", label: "تكرار") {
                            store.duplicateSelectedClip()
                        }

                        // Delete Leaving Gap option
                        clipToolbarBtn(icon: "delete.left", label: "حذف بفراغ") {
                            store.deleteSelectedClip(ripple: false)
                        }

                        // Label Color
                        Menu {
                            ForEach(ClipLabelColor.allCases) { color in
                                Button(color.arabicName) {
                                    store.updateSelectedClip({ $0.labelColor = color }, rebuildNow: false)
                                    store.saveProject()
                                }
                            }
                        } label: {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(clip.labelColor.bodyColor)
                                .frame(width: 13, height: 13)
                                .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.white.opacity(0.6), lineWidth: 0.7))
                        }
                    }
                }
            } else {
                Spacer()
            }

            // Timeline Zoom Control
            HStack(spacing: 3) {
                Button {
                    store.pixelsPerSecond = max(14, store.pixelsPerSecond - 12)
                } label: {
                    Image(systemName: "minus.magnifyingglass")
                        .font(.system(size: 10))
                        .foregroundColor(PremiereTheme.textSecondary)
                }
                .buttonStyle(.plain)

                Slider(value: $store.pixelsPerSecond, in: 14...160)
                    .tint(PremiereTheme.premiereBlue)
                    .frame(width: 48)

                Button {
                    store.pixelsPerSecond = min(160, store.pixelsPerSecond + 12)
                } label: {
                    Image(systemName: "plus.magnifyingglass")
                        .font(.system(size: 10))
                        .foregroundColor(PremiereTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.trailing, 5)
        }
    }

    private func clipToolbarBtn(icon: String, label: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                if let label = label {
                    Text(label)
                        .font(.system(size: 9, weight: .semibold))
                }
            }
            .foregroundColor(PremiereTheme.textPrimary)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(PremiereTheme.panelElevated)
            .cornerRadius(2)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Track Headers
    private func videoTrackHeader(_ track: TimelineTrack) -> some View {
        HStack(spacing: 4) {
            Button {
                store.updateTrack(track.id) { $0.isLocked.toggle() }
            } label: {
                Image(systemName: track.isLocked ? "lock.fill" : "lock.open")
                    .font(.system(size: 9))
                    .foregroundColor(track.isLocked ? PremiereTheme.premiereBlueLight : PremiereTheme.textMuted)
                    .frame(width: 15)
            }
            .buttonStyle(.plain)

            Button {
                store.setTargetTrack(track.id)
            } label: {
                Text(track.name)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(track.isTargeted ? .white : PremiereTheme.textSecondary)
                    .frame(width: 24, height: 19)
                    .background(track.isTargeted ? PremiereTheme.premiereBlue : PremiereTheme.panelElevated)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                store.updateTrack(track.id) { $0.isVisible.toggle() }
            } label: {
                Image(systemName: track.isVisible ? "eye.fill" : "eye.slash")
                    .font(.system(size: 10))
                    .foregroundColor(track.isVisible ? PremiereTheme.textSecondary : PremiereTheme.textMuted)
                    .frame(width: 18)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 5)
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
                    .frame(width: 13)
            }
            .buttonStyle(.plain)

            Button {
                store.setTargetTrack(track.id)
            } label: {
                Text(track.name)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(track.isTargeted ? .white : PremiereTheme.textSecondary)
                    .frame(width: 20, height: 18)
                    .background(track.isTargeted ? PremiereTheme.premiereBlue : PremiereTheme.panelElevated)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            Button {
                store.updateTrack(track.id) { $0.isMuted.toggle() }
            } label: {
                Text("M")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(track.isMuted ? .black : PremiereTheme.textSecondary)
                    .frame(width: 15, height: 16)
                    .background(track.isMuted ? PremiereTheme.muteGreen : PremiereTheme.panelElevated)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            Button {
                store.updateTrack(track.id) { $0.isSolo.toggle() }
            } label: {
                Text("S")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(track.isSolo ? .black : PremiereTheme.textSecondary)
                    .frame(width: 15, height: 16)
                    .background(track.isSolo ? PremiereTheme.soloAmber : PremiereTheme.panelElevated)
                    .cornerRadius(2)
            }
            .buttonStyle(.plain)

            Button {
                store.toggleVoiceoverRecording(on: track.id)
            } label: {
                Image(systemName: store.voiceoverRecorder.isRecording ? "stop.circle.fill" : "mic.fill")
                    .font(.system(size: 9.5))
                    .foregroundColor(store.voiceoverRecorder.isRecording ? PremiereTheme.recordRed : PremiereTheme.textSecondary)
                    .frame(width: 15)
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
                let stepSeconds: Double = pps < 28 ? 5.0 : (pps < 65 ? 2.0 : 1.0)

                if !store.project.sequence.clips.isEmpty {
                    let barW = CGFloat(store.project.sequence.actualDuration * pps)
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
        .highPriorityGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("timelineCanvas"))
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
                .onTapGesture(coordinateSpace: .named("timelineCanvas")) { loc in
                    // Tap empty lane space to move playhead there
                    store.focusedPanel = .timeline
                    let t = max(0, Double(loc.x) / store.pixelsPerSecond)
                    store.seekProgram(to: t)
                }

            ForEach(clips) { clip in
                TimelineClipBlockView(
                    clip: clip,
                    track: track,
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
            Rectangle()
                .fill(PremiereTheme.premiereBlue)
                .frame(width: 1.5, height: totalHeight)

            PremierePlayheadCap()
                .fill(PremiereTheme.premiereBlue)
                .frame(width: 13, height: 13)
        }
        .offset(x: x - 6.5)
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

/// Interactive Timeline Clip Block:
/// - Tap to select (or split when Razor tool is active)
/// - Once selected, dragging moves smoothly in `timelineCanvas` coordinate space (horizontally & across tracks!)
/// - Wide 24pt touch-friendly Left & Right trim handles with snapshot-based jitter-free trimming
struct TimelineClipBlockView: View {
    @EnvironmentObject var store: EditorStore
    let clip: TimelineClip
    let track: TimelineTrack
    let trackHeight: CGFloat
    let pixelsPerSecond: Double
    let isSelected: Bool

    @State private var dragInitialClip: TimelineClip? = nil
    @State private var dragInitialTrackIndex: Int? = nil
    @State private var trimInitialClip: TimelineClip? = nil
    @State private var trimInitialPartner: TimelineClip? = nil

    var body: some View {
        let width = max(28, CGFloat(clip.duration * pixelsPerSecond))
        let xOffset = CGFloat(clip.startTime * pixelsPerSecond)
        let isLinkedHighlight = store.isClipLinkedToSelection(clip.id)
        let highlighted = isSelected || isLinkedHighlight
        let isLinked = clip.linkedClipID != nil

        ZStack(alignment: .leading) {
            // Clip Body
            VStack(spacing: 0) {
                HStack(spacing: 3) {
                    // Authentic Premiere Pro [V] / [A] Tag
                    Text(clip.kind == .audio ? "A" : "V")
                        .font(.system(size: 7.5, weight: .heavy, design: .monospaced))
                        .foregroundColor(highlighted ? .black : .white.opacity(0.95))
                        .padding(.horizontal, 2.5)
                        .background(highlighted ? Color.white.opacity(0.7) : Color.black.opacity(0.32))
                        .cornerRadius(1.5)

                    if !clip.lumetri.isDefault || !clip.motion.isDefault {
                        Text("fx")
                            .font(.system(size: 7.5, weight: .bold, design: .serif))
                            .foregroundColor(.black)
                            .padding(.horizontal, 2)
                            .background(PremiereTheme.renderYellow)
                            .cornerRadius(1)
                    }
                    if clip.hasAnyKeyframes {
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 7))
                            .foregroundColor(PremiereTheme.premiereBlueLight)
                    }
                    Text(clip.name)
                        .font(.system(size: 9, weight: .semibold))
                        .underline(isLinked, color: highlighted ? .black.opacity(0.6) : .white.opacity(0.7))
                        .foregroundColor(highlighted ? .black : .white)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if abs(clip.speed - 1.0) > 0.02 {
                        Text("\(Int(clip.speed * 100))%")
                            .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                            .foregroundColor(highlighted ? .black.opacity(0.75) : .white.opacity(0.85))
                    }
                }
                .padding(.horizontal, 4)
                .frame(height: 13)
                .background(highlighted ? Color(hex: 0xD8E6F7) : clip.labelColor.headerColor)

                ZStack(alignment: .leading) {
                    (highlighted ? clip.labelColor.bodyColor.opacity(0.88) : clip.labelColor.bodyColor)

                    if let mediaID = clip.mediaAssetID,
                       clip.kind == .audio,
                       let samples = store.waveforms[mediaID],
                       !samples.isEmpty {
                        WaveformMiniView(samples: samples)
                    } else if clip.kind == .audio {
                        // Subtle audio center line while waveform loads
                        Rectangle()
                            .fill(Color.white.opacity(0.28))
                            .frame(height: 1)
                    } else if let mediaID = clip.mediaAssetID,
                              let thumb = store.thumbnails[mediaID] {
                        HStack(spacing: 1) {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                                .frame(width: min(38, max(16, width - 8)), height: trackHeight - 16)
                                .clipped()
                                .opacity(0.88)
                            Spacer(minLength: 0)
                        }
                    } else if clip.kind == .graphic {
                        HStack(spacing: 3) {
                            Image(systemName: "textformat")
                                .font(.system(size: 9.5))
                            Text(clip.graphic?.text ?? "نص")
                                .font(.system(size: 8.5))
                                .lineLimit(1)
                        }
                        .foregroundColor(.white.opacity(0.92))
                        .padding(.horizontal, 5)
                    }

                    // Keyframe Diamonds plotted right on the Timeline Clip!
                    if clip.hasAnyKeyframes {
                        ForEach(Array(clip.allKeyframeLocalTimes().enumerated()), id: \.offset) { _, localT in
                            let kx = CGFloat(localT * pixelsPerSecond)
                            Image(systemName: "diamond.fill")
                                .font(.system(size: 7.5))
                                .foregroundColor(PremiereTheme.renderYellow)
                                .shadow(color: .black.opacity(0.8), radius: 1)
                                .offset(x: min(width - 9, max(2, kx - 4)), y: 5)
                        }
                    }

                    if clip.transitionIn != .none {
                        HStack {
                            Rectangle().fill(Color.white.opacity(0.5)).frame(width: 6)
                            Spacer()
                        }
                    }
                    if clip.transitionOut != .none {
                        HStack {
                            Spacer()
                            Rectangle().fill(Color.white.opacity(0.5)).frame(width: 6)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: width, height: trackHeight - 3)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .stroke(
                        isSelected ? Color.white : (isLinkedHighlight ? PremiereTheme.premiereBlueLight : Color.black.opacity(0.65)),
                        lineWidth: highlighted ? 1.8 : 1
                    )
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
            .highPriorityGesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .named("timelineCanvas"))
                    .onChanged { value in
                        guard store.activeTool != .razor, isSelected else { return }
                        if dragInitialClip == nil {
                            store.recordHistory("تحريك \(clip.name)")
                            dragInitialClip = clip
                            dragInitialTrackIndex = track.index
                        }
                        guard let baseClip = dragInitialClip else { return }
                        let deltaSec = Double(value.translation.width) / pixelsPerSecond
                        let newStart = baseClip.startTime + deltaSec

                        var targetTrackID = baseClip.trackID
                        if let baseTrackIdx = dragInitialTrackIndex {
                            let rowShift = Int((value.translation.height / trackHeight).rounded())
                            if rowShift != 0 {
                                let newIndex: Int
                                if track.kind == .video {
                                    newIndex = max(1, min(3, baseTrackIdx - rowShift))
                                } else {
                                    newIndex = max(1, min(3, baseTrackIdx + rowShift))
                                }
                                if let dest = store.project.sequence.tracks.first(where: { $0.kind == track.kind && $0.index == newIndex }) {
                                    targetTrackID = dest.id
                                }
                            }
                        }

                        store.moveClip(clip.id, toNewStart: newStart, targetTrackID: targetTrackID)
                    }
                    .onEnded { _ in
                        if dragInitialClip != nil {
                            dragInitialClip = nil
                            dragInitialTrackIndex = nil
                            store.commitClipEdit(actionName: "تم تحريك \(clip.name)")
                        }
                    }
            )
            .contextMenu {
                if clip.linkedClipID != nil {
                    Button {
                        store.selectedClipID = clip.id
                        store.unlinkSelectedClip()
                    } label: {
                        Label("فك ربط الفيديو والصوت", systemImage: "link.badge.plus")
                    }
                    Divider()
                }
                Button {
                    store.selectedClipID = clip.id
                    store.razorSplitAtPlayhead()
                } label: {
                    Label("قص عند المؤشر", systemImage: "scissors")
                }
                Button {
                    store.selectedClipID = clip.id
                    store.trimSelectedClipStartToPlayhead()
                } label: {
                    Label("قص البداية عند المؤشر (Q)", systemImage: "arrow.right.to.line.compact")
                }
                Button {
                    store.selectedClipID = clip.id
                    store.trimSelectedClipEndToPlayhead()
                } label: {
                    Label("قص النهاية عند المؤشر (W)", systemImage: "arrow.left.to.line.compact")
                }
                Button {
                    store.selectedClipID = clip.id
                    store.duplicateSelectedClip()
                } label: {
                    Label("تكرار المقطع", systemImage: "plus.square.on.square")
                }
                Button {
                    store.selectedClipID = clip.id
                    store.updateSelectedClip { $0.isMuted.toggle() }
                } label: {
                    Label(clip.isMuted ? "إلغاء كتم المقطع" : "كتم المقطع", systemImage: clip.isMuted ? "speaker.wave.2" : "speaker.slash")
                }
                Divider()
                Button(role: .destructive) {
                    store.selectedClipID = clip.id
                    store.deleteSelectedClip(ripple: true)
                } label: {
                    Label("حذف متتابع (بدون فراغ)", systemImage: "trash")
                }
                Button(role: .destructive) {
                    store.selectedClipID = clip.id
                    store.deleteSelectedClip(ripple: false)
                } label: {
                    Label("حذف (مع ترك فراغ)", systemImage: "delete.left")
                }
            }

            // Wide 22pt Touch-Friendly Left & Right Trim Handles when Selected
            if isSelected && width > 36 {
                HStack(spacing: 0) {
                    trimHandle(isLeft: true)
                    Spacer(minLength: 0)
                    trimHandle(isLeft: false)
                }
                .frame(width: width, height: trackHeight - 3)
            }
        }
        .offset(x: xOffset)
    }

    private func trimHandle(isLeft: Bool) -> some View {
        ZStack(alignment: isLeft ? .leading : .trailing) {
            Color.clear
                .frame(width: 22, height: trackHeight - 3)
                .contentShape(Rectangle())

            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color.white)
                .frame(width: 5, height: trackHeight - 5)
                .overlay(
                    RoundedRectangle(cornerRadius: 1.5)
                        .stroke(PremiereTheme.premiereBlue, lineWidth: 1)
                )
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named("timelineCanvas"))
                .onChanged { val in
                    if trimInitialClip == nil {
                        store.recordHistory(isLeft ? "تشذيب بداية \(clip.name)" : "تشذيب نهاية \(clip.name)")
                        trimInitialClip = clip
                        trimInitialPartner = store.linkedPartner(for: clip)
                    }
                    guard let base = trimInitialClip else { return }
                    let deltaSec = Double(val.translation.width) / pixelsPerSecond
                    if isLeft {
                        store.applyTrimStart(
                            clipID: clip.id,
                            initialClip: base,
                            initialPartner: trimInitialPartner,
                            deltaSeconds: deltaSec
                        )
                    } else {
                        store.applyTrimEnd(
                            clipID: clip.id,
                            initialClip: base,
                            initialPartner: trimInitialPartner,
                            deltaSeconds: deltaSec
                        )
                    }
                }
                .onEnded { _ in
                    if trimInitialClip != nil {
                        trimInitialClip = nil
                        trimInitialPartner = nil
                        store.commitClipEdit(actionName: isLeft ? "تم تشذيب البداية" : "تم تشذيب النهاية")
                    }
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
