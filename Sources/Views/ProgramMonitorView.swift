import SwiftUI
import AVFoundation

/// Authentic Adobe Premiere Pro Program Monitor with live AVPlayer canvas,
/// Title/Action Safe Margins, SMPTE Timecode, Transport Controls, and Frame Export.
struct ProgramMonitorView: View {
    @EnvironmentObject var store: EditorStore

    var body: some View {
        PremierePanelContainer(
            isFocused: store.focusedPanel == .program,
            onFocus: { store.focusedPanel = .program }
        ) {
            HStack(spacing: 6) {
                PremiereTabItem(
                    title: "البرنامج: \(store.project.sequence.name)",
                    isActive: true
                ) {
                    store.focusedPanel = .program
                }
                Spacer()

                // Zoom selector
                Menu {
                    ForEach(["ملاءمة", "50%", "100%", "150%"], id: \.self) { z in
                        Button(z) { store.programZoomLabel = z }
                    }
                } label: {
                    Text(store.programZoomLabel)
                        .font(PremiereTheme.microFont)
                        .foregroundColor(PremiereTheme.textSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(PremiereTheme.panelElevated)
                        .cornerRadius(2)
                }

                // Safe Margins toggle
                Button {
                    store.showSafeMargins.toggle()
                } label: {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 10.5))
                        .foregroundColor(store.showSafeMargins ? PremiereTheme.premiereBlueLight : PremiereTheme.textSecondary)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 6)
            }
        } content: {
            VStack(spacing: 0) {
                // Live Video Viewport
                ZStack {
                    PremiereTheme.monitorCanvas

                    if store.project.sequence.clips.isEmpty {
                        VStack(spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(PremiereTheme.premiereIndigo.opacity(0.6))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(PremiereTheme.premiereLavender.opacity(0.5), lineWidth: 1)
                                    )
                                    .frame(width: 34, height: 34)
                                Text("Pr")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(PremiereTheme.premiereLavender)
                            }
                            Text("أضف وسائط إلى التسلسل 01")
                                .font(PremiereTheme.labelFont)
                                .foregroundColor(PremiereTheme.textSecondary)
                            Text("استورد من الصور أو الملفات أو أنشئ ألوان اختبار")
                                .font(PremiereTheme.microFont)
                                .foregroundColor(PremiereTheme.textMuted)
                        }
                    } else {
                        AVPlayerLayerView(
                            player: store.programPlayer,
                            videoGravity: store.programZoomLabel == "100%" ? .resizeAspectFill : .resizeAspect
                        )
                    }

                    // Title & Action Safe Margin Guides
                    if store.showSafeMargins {
                        GeometryReader { geo in
                            ZStack {
                                Rectangle()
                                    .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                    .padding(.horizontal, geo.size.width * 0.05)
                                    .padding(.vertical, geo.size.height * 0.05)
                                Rectangle()
                                    .stroke(PremiereTheme.premiereBlueLight.opacity(0.5), lineWidth: 1)
                                    .padding(.horizontal, geo.size.width * 0.10)
                                    .padding(.vertical, geo.size.height * 0.10)
                            }
                        }
                        .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                // Program Monitor Footer Bar (SMPTE Timecode + Premiere Transport Controls)
                HStack(spacing: 8) {
                    Text(TimecodeFormatter.format(seconds: store.currentTime, fps: store.project.sequence.fps))
                        .font(PremiereTheme.timecodeFont)
                        .foregroundColor(PremiereTheme.timecodeCyan)

                    Spacer()

                    HStack(spacing: 10) {
                        // Add Marker
                        Button {
                            store.addMarkerAtPlayhead()
                        } label: {
                            Image(systemName: "bookmark.fill")
                                .font(.system(size: 10.5))
                                .foregroundColor(PremiereTheme.markerGreen)
                        }
                        .buttonStyle(.plain)

                        // Go to Start
                        Button {
                            store.seekProgram(to: 0)
                        } label: {
                            Image(systemName: "backward.end.fill")
                                .font(.system(size: 11))
                                .foregroundColor(PremiereTheme.textPrimary)
                        }
                        .buttonStyle(.plain)

                        // Step Back 1 Frame
                        Button {
                            store.stepFrame(delta: -1)
                        } label: {
                            Image(systemName: "backward.frame.fill")
                                .font(.system(size: 11))
                                .foregroundColor(PremiereTheme.textPrimary)
                        }
                        .buttonStyle(.plain)

                        // Play / Pause
                        Button {
                            store.toggleProgramPlayback()
                        } label: {
                            Image(systemName: store.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 13))
                                .foregroundColor(store.isPlaying ? PremiereTheme.premiereBlueLight : .white)
                                .frame(width: 24, height: 22)
                                .background(PremiereTheme.panelElevated)
                                .cornerRadius(3)
                        }
                        .buttonStyle(.plain)

                        // Step Forward 1 Frame
                        Button {
                            store.stepFrame(delta: 1)
                        } label: {
                            Image(systemName: "forward.frame.fill")
                                .font(.system(size: 11))
                                .foregroundColor(PremiereTheme.textPrimary)
                        }
                        .buttonStyle(.plain)

                        // Razor Split at Playhead quick icon
                        Button {
                            store.razorSplitAtPlayhead()
                        } label: {
                            Image(systemName: "scissors")
                                .font(.system(size: 11))
                                .foregroundColor(PremiereTheme.textPrimary)
                        }
                        .buttonStyle(.plain)

                        // Export Frame (Camera icon - classic Premiere button)
                        Button {
                            store.exportCurrentFrameSnapshot()
                        } label: {
                            Image(systemName: "camera")
                                .font(.system(size: 11))
                                .foregroundColor(PremiereTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    Text(TimecodeFormatter.format(seconds: store.project.sequence.duration, fps: store.project.sequence.fps))
                        .font(PremiereTheme.timecodeSmallFont)
                        .foregroundColor(PremiereTheme.textSecondary)
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(PremiereTheme.headerBackground)
            }
        }
    }
}
