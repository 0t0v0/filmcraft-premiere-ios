import SwiftUI

/// Master Adobe Premiere Pro Workbench Layout (Landscape-locked like original desktop Premiere Pro):
/// Top-Left: Source Monitor / Effect Controls / Audio Mixer
/// Top-Right: Program Monitor (+ collapsible Lumetri Color / Effects / Sound / Graphics Inspector)
/// Bottom-Left: Project Bin / Effects / Markers / History
/// Bottom-Center: Vertical Premiere Tools Strip (V, A, B, N, R, C, Y, P, H, T)
/// Bottom-Right: Multi-Track Sequence Timeline (V1-V3 / A1-A3) + Live Stereo dB Meter
struct MainWorkbenchView: View {
    @EnvironmentObject var store: EditorStore
    @State private var showInspector: Bool = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    TopBarView(showInspector: $showInspector)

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

                // Subtle Premiere Pro Status Toast
                if let msg = store.toastMessage {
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
                        .padding(.bottom, 12)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.16), value: store.toastMessage)
        }
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: - Full Original 4-Quadrant Adobe Premiere Pro Studio Layout
    private func landscapePremiereLayout(size: CGSize) -> some View {
        let usableHeight = max(240, size.height - 34)
        let topHeight = max(130, usableHeight * 0.47)
        let leftColWidth = max(175, size.width * 0.25)
        let inspectorWidth: CGFloat = showInspector ? max(205, size.width * 0.24) : 0
        let sourceWidth = showInspector
            ? max(165, (size.width - inspectorWidth - 12) * 0.44)
            : max(180, (size.width - 9) * 0.44)

        return HStack(spacing: 3) {
            VStack(spacing: 3) {
                // Upper Half: Source Monitor / Effect Controls  +  Program Monitor
                HStack(spacing: 3) {
                    TopLeftDockView()
                        .frame(width: sourceWidth)

                    ProgramMonitorView()
                        .frame(maxWidth: .infinity)
                }
                .frame(height: topHeight)

                // Lower Half: Project Bin  +  Tools Strip  +  Multi-Track Timeline  +  Audio Meter
                HStack(spacing: 3) {
                    ProjectBinView()
                        .frame(width: leftColWidth)

                    ToolsStripView()

                    TimelineView()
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
