import SwiftUI

/// Vertical Adobe Premiere Pro Tools Strip (V, A, B, N, R, C, Y, P, H, T) + Pinned Quick Delete Button
struct ToolsStripView: View {
    @EnvironmentObject var store: EditorStore

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 3) {
                    ForEach(PremiereTool.allCases) { tool in
                        Button {
                            store.activeTool = tool
                            if tool == .type {
                                store.addGraphicTitleAtPlayhead()
                                store.activeTool = .selection
                            } else {
                                store.showToast(tool.title)
                            }
                        } label: {
                            VStack(spacing: 1) {
                                Image(systemName: tool.systemIcon)
                                    .font(.system(size: 11, weight: .medium))
                                Text(tool.rawValue)
                                    .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                                    .opacity(0.7)
                            }
                            .foregroundColor(store.activeTool == tool ? .white : PremiereTheme.textSecondary)
                            .frame(width: 26, height: 25)
                            .background(
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(store.activeTool == tool ? PremiereTheme.premiereBlue : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }

            Divider().background(PremiereTheme.subtleStroke)

            // Always-visible Quick Delete button for the selected clip
            Button {
                if store.selectedClipID != nil {
                    store.deleteSelectedClip(ripple: true)
                } else {
                    store.showToast("اضغط على الجزء المراد حذفه أولاً")
                }
            } label: {
                VStack(spacing: 1) {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text("حذف")
                        .font(.system(size: 7, weight: .bold))
                }
                .foregroundColor(store.selectedClipID != nil ? .white : PremiereTheme.textMuted)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 3)
                        .fill(store.selectedClipID != nil ? PremiereTheme.recordRed : Color.clear)
                )
            }
            .buttonStyle(.plain)
            .padding(.vertical, 3)
        }
        .frame(width: 32)
        .background(PremiereTheme.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .overlay(
            RoundedRectangle(cornerRadius: 2)
                .stroke(PremiereTheme.divider, lineWidth: 1)
        )
    }
}
