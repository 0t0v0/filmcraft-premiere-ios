import SwiftUI

/// Master Adobe Premiere Pro Workbench Layout for iPhone & iPad:
/// - Landscape: Authentic 4-Quadrant Premiere Pro Studio Dock
///   (Top-Left: Source / Effect Controls | Top-Right: Program Monitor + Optional Lumetri/Effects Inspector
///    Bottom-Left: Project Bin / Markers / History | Bottom-Center: Tools Strip | Bottom-Right: Multi-Track Timeline + Stereo Meter)
/// - Portrait: Smart Compact Premiere Pro Stacked Layout so iPhone users can edit comfortably in either orientation!
struct MainWorkbenchView: View {
    @EnvironmentObject var store: EditorStore
    @State private var showInspector: Bool = false
    @State private var compactUpperTab: Int = 0 // 0: Program, 1: Source/FX, 2: Project Bin, 3: Lumetri/Inspector

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height

            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    TopBarView(showInspector: $showInspector)

                    switch store.mode {
                    case .importMedia:
                        ImportModeView()
                    case .exportMedia:
                        ExportModeView(exporter: store.exportEngine)
                    case .edit:
                        if isLandscape {
                            landscapePremiereLayout(size: geo.size)
                        } else {
                            portraitPremiereLayout(size: geo.size)
                        }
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

    // MARK: - Landscape: Full Original 4-Quadrant Adobe Premiere Pro Studio Layout
    private func landscapePremiereLayout(size: CGSize) -> some View {
        let topHeight = max(140, (size.height - 34) * 0.48)
        let leftColWidth = max(185, size.width * 0.27)
        let inspectorWidth: CGFloat = showInspector ? max(210, size.width * 0.25) : 0

        return HStack(spacing: 3) {
            VStack(spacing: 3) {
                // Upper Half: Source Monitor / Effect Controls  +  Program Monitor
                HStack(spacing: 3) {
                    TopLeftDockView()
                        .frame(width: showInspector ? max(175, size.width * 0.26) : (size.width - 9) * 0.45)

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

    // MARK: - Portrait: Compact Stacked Premiere Pro Layout for One-Handed iPhone Editing
    private func portraitPremiereLayout(size: CGSize) -> some View {
        VStack(spacing: 3) {
            // Always-Visible Program Monitor at Top
            ProgramMonitorView()
                .frame(height: max(195, size.height * 0.28))

            // Panel Switcher Bar for Middle Premiere Dock
            HStack(spacing: 4) {
                compactDockButton("Project Bin", index: 0, icon: "folder")
                compactDockButton("Source / FX", index: 1, icon: "slider.horizontal.3")
                compactDockButton("Lumetri / Tools", index: 2, icon: "paintpalette")
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(PremiereTheme.headerBackground)

            // Middle Active Premiere Panel
            Group {
                if compactUpperTab == 0 {
                    ProjectBinView()
                } else if compactUpperTab == 1 {
                    TopLeftDockView()
                } else {
                    RightInspectorView()
                }
            }
            .frame(height: max(165, size.height * 0.24))

            // Bottom: Tools Strip + Multi-Track Timeline + Stereo Audio Meter
            HStack(spacing: 3) {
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
        .padding(3)
        .background(PremiereTheme.chromeBackground)
    }

    private func compactDockButton(_ title: String, index: Int, icon: String) -> some View {
        Button {
            compactUpperTab = index
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9.5))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundColor(compactUpperTab == index ? .white : PremiereTheme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(compactUpperTab == index ? PremiereTheme.premiereBlue : PremiereTheme.panelElevated)
            .cornerRadius(3)
        }
        .buttonStyle(.plain)
    }
}
