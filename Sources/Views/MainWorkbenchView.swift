import SwiftUI

/// Master Adobe Premiere Pro Workbench Layout (Landscape-locked like original desktop Premiere Pro):
/// Top-Left: Source Monitor / Effect Controls / Audio Mixer
/// Top-Right: Program Monitor (+ collapsible Lumetri Color / Effects / Sound / Graphics Inspector)
/// Bottom-Left: Project Bin / Effects / Markers / History (collapsible for full-width timeline editing)
/// Bottom-Center: Vertical Premiere Tools Strip (V, A, B, N, R, C, Y, P, H, T)
/// Bottom-Right: Multi-Track Sequence Timeline (V1-V3 / A1-A3) + Live Stereo dB Meter
struct MainWorkbenchView: View {
    @EnvironmentObject var store: EditorStore
    @State private var showLeftDock: Bool = true
    @State private var showInspector: Bool = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    TopBarView(showLeftDock: $showLeftDock, showInspector: $showInspector)

                    switch store.mode {
                    case .importMedia:
                        ImportModeView()
                    case .exportMedia:
                        ExportModeView(exporter: store.exportEngine)
                    case .edit:
                        landscapePremiereLayout(size: geo.size)
                    }
                }
                .background(PremiereTheme.chromeBackground)

                // Importing Media Loading HUD
                if store.isImporting {
                    VStack {
                        Spacer()
                        HStack(spacing: 10) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: PremiereTheme.premiereBlueLight))
                            Text(store.importingLabel.isEmpty ? "جاري استيراد الوسائط..." : store.importingLabel)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(PremiereTheme.headerBackground.opacity(0.96))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(PremiereTheme.premiereBlue, lineWidth: 1.2)
                                )
                        )
                        .shadow(color: .black.opacity(0.55), radius: 10)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.28))
                }

                // Subtle Premiere Pro Status Toast
                if let msg = store.toastMessage, !store.isImporting {
                    Text(msg)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(PremiereTheme.headerBackground.opacity(0.95))
                                .overlay(
                                    Capsule()
                                        .stroke(PremiereTheme.premiereBlue, lineWidth: 1)
                                )
                        )
                        .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                        .padding(.bottom, 10)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.16), value: store.toastMessage)
            .animation(.easeInOut(duration: 0.16), value: store.isImporting)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: - Full Original 4-Quadrant Adobe Premiere Pro Studio Layout
    private func landscapePremiereLayout(size: CGSize) -> some View {
        let usableHeight = max(240, size.height - 34)
        let topHeight = max(125, usableHeight * 0.45)
        let leftColWidth = showLeftDock ? max(155, min(215, size.width * 0.23)) : 0
        let inspectorWidth: CGFloat = showInspector ? max(195, min(250, size.width * 0.25)) : 0
        let remainingTopWidth = max(240, size.width - inspectorWidth - 12)
        let sourceWidth = showLeftDock ? max(165, remainingTopWidth * 0.42) : 0

        return HStack(spacing: 3) {
            VStack(spacing: 3) {
                // Upper Half: Source Monitor / Effect Controls  +  Program Monitor
                HStack(spacing: 3) {
                    if showLeftDock {
                        TopLeftDockView()
                            .frame(width: sourceWidth)
                    }

                    ProgramMonitorView()
                        .frame(maxWidth: .infinity)
                }
                .frame(height: topHeight)

                // Lower Half: Project Bin  +  Tools Strip  +  Multi-Track Timeline  +  Audio Meter
                HStack(spacing: 3) {
                    if showLeftDock {
                        ProjectBinView()
                            .frame(width: leftColWidth)
                    }

                    ToolsStripView()

                    TimelineView(showLeftDock: $showLeftDock, showInspector: $showInspector)
                        .frame(maxWidth: .infinity)

                    AudioMeterView(
                        leftLevel: store.leftMeterLevel,
                        rightLevel: store.rightMeterLevel
                    )
                }
                .frame(maxHeight: .infinity)
            }

            // Right Collapsible Lumetri Color / Effects / Sound / Graphics Inspector
            if showInspector {
                RightInspectorView()
                    .frame(width: inspectorWidth)
            }
        }
        .padding(3)
        .background(PremiereTheme.chromeBackground)
    }
}
