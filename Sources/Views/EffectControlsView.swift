import SwiftUI

/// Authentic Adobe Premiere Pro Effect Controls Panel:
/// Motion (Position, Scale, Rotation), Opacity, Time Remapping (Speed), Transitions, and Audio Volume.
struct EffectControlsView: View {
    @EnvironmentObject var store: EditorStore
    @State private var motionExpanded = true
    @State private var opacityExpanded = true
    @State private var speedExpanded = true
    @State private var audioExpanded = true

    var body: some View {
        if let clip = store.selectedClip {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    // Selected Clip Header
                    HStack {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(clip.labelColor.bodyColor)
                            .frame(width: 8, height: 14)
                        Text(clip.name)
                            .font(PremiereTheme.panelTitleFont)
                            .foregroundColor(PremiereTheme.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        Button("Reset All") {
                            store.updateSelectedClip {
                                $0.motion = MotionTransform()
                                $0.speed = 1.0
                                $0.volume = 1.0
                            }
                            store.showToast("Reset Effect Controls")
                        }
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(PremiereTheme.premiereBlueLight)
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 6)

                    // Video Motion Section
                    if clip.kind != .audio {
                        sectionHeader(title: "Motion", icon: "move.3d", expanded: $motionExpanded) {
                            store.updateSelectedClip { $0.motion = MotionTransform() }
                        }

                        if motionExpanded {
                            VStack(spacing: 5) {
                                controlSliderRow(
                                    label: "Position X",
                                    value: Binding(
                                        get: { clip.motion.positionX },
                                        set: { v in store.updateSelectedClip({ $0.motion.positionX = v }, rebuildNow: false) }
                                    ),
                                    range: -1.0...1.0,
                                    formatted: String(format: "%.0f px", clip.motion.positionX * 960)
                                )
                                controlSliderRow(
                                    label: "Position Y",
                                    value: Binding(
                                        get: { clip.motion.positionY },
                                        set: { v in store.updateSelectedClip({ $0.motion.positionY = v }, rebuildNow: false) }
                                    ),
                                    range: -1.0...1.0,
                                    formatted: String(format: "%.0f px", clip.motion.positionY * 540)
                                )
                                controlSliderRow(
                                    label: "Scale",
                                    value: Binding(
                                        get: { clip.motion.scale },
                                        set: { v in store.updateSelectedClip({ $0.motion.scale = v }, rebuildNow: false) }
                                    ),
                                    range: 10...300,
                                    formatted: String(format: "%.1f%%", clip.motion.scale)
                                )
                                controlSliderRow(
                                    label: "Rotation",
                                    value: Binding(
                                        get: { clip.motion.rotation },
                                        set: { v in store.updateSelectedClip({ $0.motion.rotation = v }, rebuildNow: false) }
                                    ),
                                    range: -180...180,
                                    formatted: String(format: "%.1f°", clip.motion.rotation)
                                )
                            }
                            .padding(.horizontal, 10)
                        }

                        sectionHeader(title: "Opacity", icon: "circle.lefthalf.filled", expanded: $opacityExpanded) {
                            store.updateSelectedClip { $0.motion.opacity = 100.0 }
                        }

                        if opacityExpanded {
                            controlSliderRow(
                                label: "Opacity",
                                value: Binding(
                                    get: { clip.motion.opacity },
                                    set: { v in store.updateSelectedClip({ $0.motion.opacity = v }, rebuildNow: false) }
                                ),
                                range: 0...100,
                                formatted: String(format: "%.0f%%", clip.motion.opacity)
                            )
                            .padding(.horizontal, 10)
                        }
                    }

                    // Time Remapping / Speed
                    sectionHeader(title: "Time Remapping", icon: "gauge.with.dots.needle.67percent", expanded: $speedExpanded) {
                        store.setSelectedClipSpeed(1.0, commit: true)
                    }

                    if speedExpanded {
                        HStack(spacing: 6) {
                            Image(systemName: "stopwatch")
                                .font(.system(size: 9))
                                .foregroundColor(PremiereTheme.textMuted)
                            Text("Speed")
                                .font(PremiereTheme.microFont)
                                .foregroundColor(PremiereTheme.textSecondary)
                                .frame(width: 56, alignment: .leading)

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
                                .frame(width: 48, alignment: .trailing)
                        }
                        .padding(.horizontal, 10)
                    }

                    // Audio Volume
                    if clip.kind == .video || clip.kind == .audio {
                        sectionHeader(title: "Audio Volume", icon: "speaker.wave.2.fill", expanded: $audioExpanded) {
                            store.updateSelectedClip { $0.volume = 1.0 }
                        }

                        if audioExpanded {
                            controlSliderRow(
                                label: "Level",
                                value: Binding(
                                    get: { clip.volume },
                                    set: { v in store.updateSelectedClip({ $0.volume = v }, rebuildNow: false) }
                                ),
                                range: 0.0...2.0,
                                formatted: String(format: "%.0f%%", clip.volume * 100)
                            )
                            .padding(.horizontal, 10)
                        }
                    }

                    Spacer(minLength: 10)
                }
            }
        } else {
            VStack(spacing: 6) {
                Spacer()
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18))
                    .foregroundColor(PremiereTheme.textMuted)
                Text("Select a clip on the Timeline")
                    .font(PremiereTheme.labelFont)
                    .foregroundColor(PremiereTheme.textSecondary)
                Text("to edit Motion, Opacity, Speed & Volume")
                    .font(PremiereTheme.microFont)
                    .foregroundColor(PremiereTheme.textMuted)
                Spacer()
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

    private func controlSliderRow(
        label: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        formatted: String
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "stopwatch")
                .font(.system(size: 9))
                .foregroundColor(PremiereTheme.textMuted)
            Text(label)
                .font(PremiereTheme.microFont)
                .foregroundColor(PremiereTheme.textSecondary)
                .frame(width: 56, alignment: .leading)

            Slider(value: value, in: range) { editing in
                if !editing {
                    store.saveAndRebuild(seekTo: store.currentTime)
                }
            }
            .tint(PremiereTheme.premiereBlue)

            Text(formatted)
                .font(PremiereTheme.monoNumeric)
                .foregroundColor(PremiereTheme.timecodeCyan)
                .frame(width: 48, alignment: .trailing)
        }
    }
}
