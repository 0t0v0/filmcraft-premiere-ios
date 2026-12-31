import SwiftUI

/// Authentic Adobe Premiere Pro Effect Controls Panel with Full Keyframe Animation Engine:
/// - Mini Clip Keyframe Timeline scrubber showing all keyframe diamonds (◆) & synced blue playhead
/// - Stopwatch (⏱) toggle per parameter + Previous (`‹`) / Add-Remove (`◆`) / Next (`›`) keyframe buttons
/// - Auto-Keyframing when stopwatch is enabled + Easy Ease / Linear / Ease In / Ease Out / Hold interpolation
/// - Quick 1-Tap Animation Presets (Zoom In, Zoom Out, Fade In/Out, Slide Left, Spin 360°)
struct EffectControlsView: View {
    @EnvironmentObject var store: EditorStore
    @State private var motionExpanded = true
    @State private var opacityExpanded = true
    @State private var colorAnimExpanded = false
    @State private var speedExpanded = true
    @State private var audioExpanded = true
    @State private var selectedInterpolation: KeyframeInterpolation = .easeInOut

    var body: some View {
        if let clip = store.selectedClip {
            let localTime = max(0.0, min(clip.duration, store.currentTime - clip.startTime))

            VStack(spacing: 0) {
                // Header: Clip Name + Easing Picker + Presets Menu + Reset
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(clip.labelColor.bodyColor)
                        .frame(width: 7, height: 13)

                    Text(clip.name)
                        .font(PremiereTheme.panelTitleFont)
                        .foregroundColor(PremiereTheme.textPrimary)
                        .lineLimit(1)

                    Spacer()

                    // Easing / Interpolation Selector (Easy Ease / Linear / Hold)
                    Menu {
                        ForEach(KeyframeInterpolation.allCases) { interp in
                            Button {
                                selectedInterpolation = interp
                                for prop in KeyframeProperty.allCases {
                                    if clip.isKeyframeEnabled(for: prop) {
                                        store.setKeyframeInterpolation(interp, for: prop)
                                    }
                                }
                            } label: {
                                Text(interp.arabicName)
                            }
                        }
                    } label: {
                        HStack(spacing: 2) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 8.5))
                            Text(selectedInterpolation.arabicName)
                                .font(.system(size: 8.5, weight: .semibold))
                        }
                        .foregroundColor(PremiereTheme.premiereBlueLight)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(PremiereTheme.premiereBlue.opacity(0.16))
                        .cornerRadius(2)
                    }

                    // 1-Tap Keyframe Animation Presets
                    Menu {
                        ForEach(EditorStore.KeyframePresetKind.allCases) { preset in
                            Button(preset.rawValue) {
                                store.applyKeyframePreset(preset)
                            }
                        }
                    } label: {
                        HStack(spacing: 2) {
                            Image(systemName: "diamond.fill")
                                .font(.system(size: 7.5))
                            Text("قوالب")
                                .font(.system(size: 8.5, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(PremiereTheme.premiereBlue)
                        .cornerRadius(2)
                    }

                    Button("إعادة ضبط") {
                        store.updateSelectedClip {
                            $0.motion = MotionTransform()
                            $0.speed = 1.0
                            $0.volume = 1.0
                            $0.keyframeTracks.removeAll()
                        }
                        store.showToast("تمت إعادة ضبط المؤثرات والكي فريم")
                    }
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(PremiereTheme.textSecondary)
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(PremiereTheme.headerBackground)

                // Authentic Premiere Pro Mini Keyframe Timeline Ruler (inside Effect Controls!)
                keyframeMiniTimeline(clip: clip, localTime: localTime)

                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        // Video Motion Section
                        if clip.kind != .audio {
                            sectionHeader(title: "الحركة", icon: "move.3d", expanded: $motionExpanded) {
                                store.updateSelectedClip {
                                    $0.motion = MotionTransform()
                                    for p in [KeyframeProperty.positionX, .positionY, .scale, .rotation] {
                                        $0.keyframeTracks.removeValue(forKey: p.rawValue)
                                    }
                                }
                            }

                            if motionExpanded {
                                VStack(spacing: 4) {
                                    keyframeControlRow(
                                        clip: clip,
                                        localTime: localTime,
                                        property: .positionX,
                                        label: "الموضع س",
                                        range: -1.0...1.0,
                                        format: { String(format: "%.0f", $0 * 960) }
                                    )
                                    keyframeControlRow(
                                        clip: clip,
                                        localTime: localTime,
                                        property: .positionY,
                                        label: "الموضع ص",
                                        range: -1.0...1.0,
                                        format: { String(format: "%.0f", $0 * 540) }
                                    )
                                    keyframeControlRow(
                                        clip: clip,
                                        localTime: localTime,
                                        property: .scale,
                                        label: "الحجم",
                                        range: 10...300,
                                        format: { String(format: "%.0f%%", $0) }
                                    )
                                    keyframeControlRow(
                                        clip: clip,
                                        localTime: localTime,
                                        property: .rotation,
                                        label: "الدوران",
                                        range: -360...360,
                                        format: { String(format: "%.0f°", $0) }
                                    )
                                }
                                .padding(.horizontal, 6)
                            }

                            // Opacity Section
                            sectionHeader(title: "الشفافية", icon: "circle.lefthalf.filled", expanded: $opacityExpanded) {
                                store.updateSelectedClip {
                                    $0.motion.opacity = 100.0
                                    $0.keyframeTracks.removeValue(forKey: KeyframeProperty.opacity.rawValue)
                                }
                            }

                            if opacityExpanded {
                                keyframeControlRow(
                                    clip: clip,
                                    localTime: localTime,
                                    property: .opacity,
                                    label: "الشفافية",
                                    range: 0...100,
                                    format: { String(format: "%.0f%%", $0) }
                                )
                                .padding(.horizontal, 6)
                            }

                            // Animatable Exposure & Blur Keyframes
                            sectionHeader(title: "كي فريم التعريض والتمويه", icon: "sparkles", expanded: $colorAnimExpanded) {
                                store.updateSelectedClip {
                                    $0.lumetri.exposure = 0
                                    $0.lumetri.blur = 0
                                    $0.keyframeTracks.removeValue(forKey: KeyframeProperty.exposure.rawValue)
                                    $0.keyframeTracks.removeValue(forKey: KeyframeProperty.blur.rawValue)
                                }
                            }

                            if colorAnimExpanded {
                                VStack(spacing: 4) {
                                    keyframeControlRow(
                                        clip: clip,
                                        localTime: localTime,
                                        property: .exposure,
                                        label: "التعريض",
                                        range: -3.0...3.0,
                                        format: { String(format: "%.2f", $0) }
                                    )
                                    keyframeControlRow(
                                        clip: clip,
                                        localTime: localTime,
                                        property: .blur,
                                        label: "التمويه",
                                        range: 0...30,
                                        format: { String(format: "%.0fpx", $0) }
                                    )
                                }
                                .padding(.horizontal, 6)
                            }
                        }

                        // Time Remapping / Speed
                        sectionHeader(title: "تغيير السرعة", icon: "gauge.with.dots.needle.67percent", expanded: $speedExpanded) {
                            store.setSelectedClipSpeed(1.0, commit: true)
                        }

                        if speedExpanded {
                            HStack(spacing: 5) {
                                Text("السرعة")
                                    .font(PremiereTheme.microFont)
                                    .foregroundColor(PremiereTheme.textSecondary)
                                    .frame(width: 44, alignment: .leading)

                                Slider(
                                    value: Binding(
                                        get: { clip.speed },
                                        set: { v in store.setSelectedClipSpeed(v, commit: false) }
                                    ),
                                    in: 0.25...4.0
                                ) { editing in
                                    if !editing {
                                        store.setSelectedClipSpeed(clip.speed, commit: true)
                                    }
                                }
                                .tint(PremiereTheme.premiereBlue)

                                Text(String(format: "%.0f%%", clip.speed * 100))
                                    .font(PremiereTheme.monoNumeric)
                                    .foregroundColor(PremiereTheme.timecodeCyan)
                                    .frame(width: 42, alignment: .trailing)
                            }
                            .padding(.horizontal, 8)
                        }

                        // Audio Volume Keyframes (on Audio Clips, with 1-tap jump from linked Video Clips)
                        if clip.kind == .audio {
                            sectionHeader(title: "مستوى الصوت", icon: "speaker.wave.2.fill", expanded: $audioExpanded) {
                                store.updateSelectedClip {
                                    $0.volume = 1.0
                                    $0.keyframeTracks.removeValue(forKey: KeyframeProperty.volume.rawValue)
                                }
                            }

                            if audioExpanded {
                                keyframeControlRow(
                                    clip: clip,
                                    localTime: localTime,
                                    property: .volume,
                                    label: "الصوت",
                                    range: 0.0...2.0,
                                    format: { String(format: "%.0f%%", $0 * 100) }
                                )
                                .padding(.horizontal, 6)
                            }
                        } else if let linkedAudio = store.linkedPartner(for: clip), linkedAudio.kind == .audio {
                            Button {
                                store.selectedClipID = linkedAudio.id
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "waveform")
                                        .font(.system(size: 10))
                                        .foregroundColor(PremiereTheme.muteGreen)
                                    Text("تعديل مستوى وكي فريم الصوت المرتبط (A1)")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundColor(PremiereTheme.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 9))
                                        .foregroundColor(PremiereTheme.textSecondary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(PremiereTheme.headerBackground)
                                .cornerRadius(3)
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 6)
                        }

                        Spacer(minLength: 10)
                    }
                    .padding(.top, 4)
                }
            }
        } else {
            VStack(spacing: 6) {
                Spacer()
                Image(systemName: "diamond")
                    .font(.system(size: 18))
                    .foregroundColor(PremiereTheme.premiereBlueLight)
                Text("التحكم بالمؤثرات والكي فريم")
                    .font(PremiereTheme.panelTitleFont)
                    .foregroundColor(PremiereTheme.textSecondary)
                Text("اختر مقطعاً في التايملاين لتحريك الحركة والشفافية والصوت والتمويه بالكي فريم (◆)")
                    .font(PremiereTheme.microFont)
                    .foregroundColor(PremiereTheme.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                Spacer()
            }
        }
    }

    // MARK: - Mini Keyframe Timeline Scrubber
    private func keyframeMiniTimeline(clip: TimelineClip, localTime: Double) -> some View {
        let kfTimes = clip.allKeyframeLocalTimes()
        let dur = max(0.1, clip.duration)

        return HStack(spacing: 6) {
            Text(TimecodeFormatter.shortDuration(seconds: localTime))
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .foregroundColor(PremiereTheme.timecodeCyan)
                .frame(width: 38, alignment: .leading)

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let playX = CGFloat(localTime / dur) * w

                ZStack(alignment: .leading) {
                    // Track rail
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(hex: 0x121212))
                        .frame(height: 14)

                    // Keyframe Diamonds plotted across clip duration
                    ForEach(Array(kfTimes.enumerated()), id: \.offset) { _, t in
                        let kx = CGFloat(t / dur) * w
                        let isNearPlayhead = abs(t - localTime) <= 0.06
                        Image(systemName: "diamond.fill")
                            .font(.system(size: 8))
                            .foregroundColor(isNearPlayhead ? PremiereTheme.premiereBlueLight : PremiereTheme.renderYellow)
                            .position(x: min(w - 5, max(5, kx)), y: 7)
                    }

                    // Synced Premiere Blue Playhead Needle
                    Rectangle()
                        .fill(PremiereTheme.premiereBlue)
                        .frame(width: 2, height: 16)
                        .offset(x: min(w - 2, max(0, playX)))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            let ratio = max(0, min(1, Double(val.location.x / w)))
                            store.seekProgram(to: clip.startTime + ratio * dur)
                        }
                )
            }
            .frame(height: 16)

            Text("\(kfTimes.count) ◆")
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundColor(kfTimes.isEmpty ? PremiereTheme.textMuted : PremiereTheme.renderYellow)
                .frame(width: 28, alignment: .trailing)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Color(hex: 0x191919))
        .overlay(
            Rectangle().fill(PremiereTheme.divider).frame(height: 1),
            alignment: .bottom
        )
    }

    // MARK: - Single Keyframeable Premiere Pro Parameter Row
    private func keyframeControlRow(
        clip: TimelineClip,
        localTime: Double,
        property: KeyframeProperty,
        label: String,
        range: ClosedRange<Double>,
        format: (Double) -> String
    ) -> some View {
        let isEnabled = clip.isKeyframeEnabled(for: property)
        let hasKFAtPlayhead = clip.keyframeAt(localTime: localTime, for: property) != nil
        let evaluated = clip.evaluatedValue(for: property, at: localTime)
        let kfCount = clip.keyframeTrack(for: property).keyframes.count

        return HStack(spacing: 4) {
            // 1. Premiere Pro Stopwatch Toggle (⏱)
            Button {
                store.toggleKeyframeStopwatch(for: property)
            } label: {
                Image(systemName: isEnabled ? "stopwatch.fill" : "stopwatch")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isEnabled ? PremiereTheme.premiereBlueLight : PremiereTheme.textMuted)
                    .frame(width: 18, height: 20)
            }
            .buttonStyle(.plain)

            // 2. Parameter Name
            Text(label)
                .font(PremiereTheme.microFont)
                .foregroundColor(isEnabled ? PremiereTheme.textPrimary : PremiereTheme.textSecondary)
                .frame(width: 40, alignment: .leading)
                .lineLimit(1)

            // 3. Value Slider (auto-keyframes when Stopwatch is ON)
            Slider(
                value: Binding(
                    get: { evaluated },
                    set: { newVal in
                        store.setAnimatedPropertyValue(
                            newVal,
                            for: property,
                            interpolation: selectedInterpolation,
                            commit: false
                        )
                    }
                ),
                in: range
            ) { editing in
                if !editing {
                    store.setAnimatedPropertyValue(
                        clip.evaluatedValue(for: property, at: localTime),
                        for: property,
                        interpolation: selectedInterpolation,
                        commit: true
                    )
                }
            }
            .tint(isEnabled ? PremiereTheme.premiereBlueLight : PremiereTheme.premiereBlue)

            // 4. Live Evaluated Value Readout
            Text(format(evaluated))
                .font(PremiereTheme.monoNumeric)
                .foregroundColor(PremiereTheme.timecodeCyan)
                .frame(width: 38, alignment: .trailing)

            // 5. Premiere Keyframe Navigation: ‹ ◆ ›
            HStack(spacing: 2) {
                Button {
                    store.jumpToPreviousKeyframe(for: property)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(kfCount > 0 ? PremiereTheme.textSecondary : PremiereTheme.textMuted.opacity(0.4))
                        .frame(width: 13, height: 18)
                }
                .disabled(kfCount == 0)
                .buttonStyle(.plain)

                Button {
                    store.toggleKeyframeAtPlayhead(for: property, interpolation: selectedInterpolation)
                } label: {
                    Image(systemName: hasKFAtPlayhead ? "diamond.fill" : "diamond")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(hasKFAtPlayhead ? PremiereTheme.premiereBlueLight : (isEnabled ? PremiereTheme.renderYellow : PremiereTheme.textSecondary))
                        .frame(width: 16, height: 18)
                }
                .buttonStyle(.plain)

                Button {
                    store.jumpToNextKeyframe(for: property)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(kfCount > 0 ? PremiereTheme.textSecondary : PremiereTheme.textMuted.opacity(0.4))
                        .frame(width: 13, height: 18)
                }
                .disabled(kfCount == 0)
                .buttonStyle(.plain)
            }
        }
    }

    private func sectionHeader(title: String, icon: String, expanded: Binding<Bool>, onReset: @escaping () -> Void) -> some View {
        HStack(spacing: 5) {
            Button {
                expanded.wrappedValue.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                    Image(systemName: icon)
                        .font(.system(size: 9.5))
                        .foregroundColor(PremiereTheme.premiereBlueLight)
                    Text(title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(PremiereTheme.textPrimary)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            Button(action: onReset) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 9.5))
                    .foregroundColor(PremiereTheme.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(PremiereTheme.headerBackground)
    }
}
