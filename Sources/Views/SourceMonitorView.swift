import SwiftUI
import AVFoundation

/// Top-Left Premiere Pro Dock: Source Monitor | Effect Controls | Audio Clip Mixer
struct TopLeftDockView: View {
    @EnvironmentObject var store: EditorStore

    var body: some View {
        PremierePanelContainer(
            isFocused: store.focusedPanel == .source,
            onFocus: { store.focusedPanel = .source }
        ) {
            HStack(spacing: 0) {
                ForEach(TopLeftTab.allCases) { tab in
                    PremiereTabItem(
                        title: tabTitle(tab),
                        isActive: store.topLeftTab == tab
                    ) {
                        store.topLeftTab = tab
                        store.focusedPanel = .source
                    }
                }
                Spacer()
            }
        } content: {
            switch store.topLeftTab {
            case .sourceMonitor:
                SourceMonitorContentView()
            case .effectControls:
                EffectControlsView()
            case .audioClipMixer:
                AudioClipMixerInlineView()
            }
        }
    }

    private func tabTitle(_ tab: TopLeftTab) -> String {
        switch tab {
        case .sourceMonitor:
            if let m = store.selectedMedia {
                return "المصدر: \(m.name)"
            }
            return "المصدر: (فارغ)"
        case .effectControls:
            return "التحكم بالمؤثرات"
        case .audioClipMixer:
            return "مازج الصوت"
        }
    }
}

struct SourceMonitorContentView: View {
    @EnvironmentObject var store: EditorStore

    var body: some View {
        VStack(spacing: 0) {
            // Video / Image / Audio Canvas
            ZStack {
                PremiereTheme.monitorCanvas

                if let media = store.selectedMedia {
                    if media.kind == .video {
                        AVPlayerLayerView(player: store.sourcePlayer)
                    } else if media.kind == .image, let thumb = store.thumbnails[media.id] {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFit()
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "waveform")
                                .font(.system(size: 26))
                                .foregroundColor(PremiereTheme.premiereBlueLight)
                            Text(media.name)
                                .font(PremiereTheme.panelTitleFont)
                                .foregroundColor(PremiereTheme.textPrimary)
                        }
                    }
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: "film")
                            .font(.system(size: 20))
                            .foregroundColor(PremiereTheme.textMuted)
                        Text("اضغط على مقطع في صندوق المشروع")
                            .font(PremiereTheme.microFont)
                            .foregroundColor(PremiereTheme.textMuted)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Source Scrubber with In/Out Highlight
            if let media = store.selectedMedia {
                VStack(spacing: 3) {
                    GeometryReader { geo in
                        let w = max(1, geo.size.width)
                        let dur = max(0.1, media.duration)
                        let inX = CGFloat(store.sourceInTime / dur) * w
                        let outX = CGFloat(store.sourceOutTime / dur) * w
                        let curX = CGFloat(store.sourceCurrentTime / dur) * w

                        ZStack(alignment: .leading) {
                            Rectangle()
                                .fill(Color(hex: 0x161616))
                                .frame(height: 12)

                            // In/Out Range Highlight
                            Rectangle()
                                .fill(PremiereTheme.premiereBlue.opacity(0.35))
                                .frame(width: max(4, outX - inX), height: 12)
                                .offset(x: inX)

                            // Blue Playhead
                            Rectangle()
                                .fill(PremiereTheme.premiereBlueLight)
                                .frame(width: 2, height: 14)
                                .offset(x: min(w - 2, max(0, curX)))
                        }
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    let ratio = max(0, min(1, Double(val.location.x / w)))
                                    store.seekSource(to: ratio * dur)
                                }
                        )
                    }
                    .frame(height: 14)
                    .padding(.horizontal, 6)

                    // Timecode & Transport Bar
                    HStack(spacing: 6) {
                        Text(TimecodeFormatter.format(seconds: store.sourceCurrentTime, fps: media.fps))
                            .font(PremiereTheme.timecodeSmallFont)
                            .foregroundColor(PremiereTheme.timecodeCyan)

                        Spacer()

                        // Mark In `{`
                        sourceBtn("bracket.square.left", fallback: "arrow.right.to.line.compact") {
                            store.markSourceIn()
                        }
                        // Mark Out `}`
                        sourceBtn("bracket.square.right", fallback: "arrow.left.to.line.compact") {
                            store.markSourceOut()
                        }
                        // Play/Pause
                        Button {
                            store.toggleSourcePlayback()
                        } label: {
                            Image(systemName: store.isSourcePlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 11))
                                .foregroundColor(PremiereTheme.textPrimary)
                                .frame(width: 22, height: 20)
                        }
                        .buttonStyle(.plain)

                        // Insert (,)
                        Button {
                            store.insertFromSourceMonitor(overwrite: false)
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "arrow.down.to.line")
                                    .font(.system(size: 9.5, weight: .bold))
                                Text("إدراج")
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .foregroundColor(PremiereTheme.textPrimary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(PremiereTheme.panelElevated)
                            .cornerRadius(2)
                        }
                        .buttonStyle(.plain)

                        // Overwrite (.)
                        Button {
                            store.insertFromSourceMonitor(overwrite: true)
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "arrow.down.square")
                                    .font(.system(size: 9.5, weight: .bold))
                                Text("استبدال")
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(PremiereTheme.premiereBlue)
                            .cornerRadius(2)
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Text(TimecodeFormatter.format(seconds: media.duration, fps: media.fps))
                            .font(PremiereTheme.timecodeSmallFont)
                            .foregroundColor(PremiereTheme.textSecondary)
                    }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                }
                .background(PremiereTheme.headerBackground)
            }
        }
    }

    private func sourceBtn(_ primary: String, fallback: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: fallback)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(PremiereTheme.textSecondary)
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.plain)
    }
}

/// Compact Premiere Pro Audio Clip / Track Mixer inside Top-Left Dock
struct AudioClipMixerInlineView: View {
    @EnvironmentObject var store: EditorStore

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.project.sequence.audioTracksAscending) { track in
                    VStack(spacing: 6) {
                        Text(track.name)
                            .font(PremiereTheme.panelTitleFont)
                            .foregroundColor(PremiereTheme.premiereBlueLight)

                        HStack(spacing: 4) {
                            Button {
                                store.updateTrack(track.id) { $0.isMuted.toggle() }
                            } label: {
                                Text("M")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .frame(width: 20, height: 18)
                                    .background(track.isMuted ? PremiereTheme.muteGreen : PremiereTheme.panelElevated)
                                    .foregroundColor(track.isMuted ? .black : PremiereTheme.textSecondary)
                                    .cornerRadius(2)
                            }
                            .buttonStyle(.plain)

                            Button {
                                store.updateTrack(track.id) { $0.isSolo.toggle() }
                            } label: {
                                Text("S")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .frame(width: 20, height: 18)
                                    .background(track.isSolo ? PremiereTheme.soloAmber : PremiereTheme.panelElevated)
                                    .foregroundColor(track.isSolo ? .black : PremiereTheme.textSecondary)
                                    .cornerRadius(2)
                            }
                            .buttonStyle(.plain)
                        }

                        Slider(
                            value: Binding(
                                get: { track.volumeDB },
                                set: { newVal in
                                    store.updateTrack(track.id) { $0.volumeDB = newVal }
                                }
                            ),
                            in: -48...6
                        )
                        .tint(PremiereTheme.premiereBlue)
                        .frame(width: 82)

                        Text(String(format: "%+.1f dB", track.volumeDB))
                            .font(PremiereTheme.monoNumeric)
                            .foregroundColor(PremiereTheme.timecodeCyan)
                    }
                    .padding(8)
                    .background(PremiereTheme.headerBackground)
                    .cornerRadius(4)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(PremiereTheme.subtleStroke, lineWidth: 1)
                    )
                }
            }
            .padding(8)
        }
    }
}
