import SwiftUI

/// Authentic Adobe Premiere Pro Header Bar:
/// [Pr Badge] [Import | Edit | Export]   [Assembly | Editing | Color | Effects | Audio | Captions]   [Undo | Redo | Save | Quick Export]
struct TopBarView: View {
    @EnvironmentObject var store: EditorStore
    @Binding var showLeftDock: Bool
    @Binding var showInspector: Bool

    var body: some View {
        HStack(spacing: 8) {
            // Premiere Pro × FilmCraft Identity Badge
            HStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(PremiereTheme.premiereIndigo)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(PremiereTheme.premiereLavender, lineWidth: 1.2)
                        )
                        .frame(width: 22, height: 22)
                    Text("Pr")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PremiereTheme.premiereLavender)
                }

                // Mode Switcher: Import | Edit | Export
                HStack(spacing: 2) {
                    ForEach(EditorMode.allCases) { m in
                        Button {
                            store.mode = m
                        } label: {
                            Text(m.rawValue)
                                .font(.system(size: 11, weight: store.mode == m ? .semibold : .medium))
                                .foregroundColor(store.mode == m ? .white : PremiereTheme.textSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(store.mode == m ? PremiereTheme.premiereBlue : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()
                .frame(height: 16)
                .background(PremiereTheme.subtleStroke)

            // Workspace Tabs (scrollable for smaller iPhone widths)
            if store.mode == .edit {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(PremiereWorkspace.allCases) { ws in
                            Button {
                                store.switchWorkspace(ws)
                                if ws == .color || ws == .effects || ws == .audio || ws == .captions {
                                    showInspector = true
                                }
                            } label: {
                                Text(ws.rawValue)
                                    .font(.system(size: 10.5, weight: store.workspace == ws ? .semibold : .regular))
                                    .foregroundColor(store.workspace == ws ? PremiereTheme.premiereBlueLight : PremiereTheme.textSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .overlay(
                                        Rectangle()
                                            .fill(store.workspace == ws ? PremiereTheme.premiereBlue : Color.clear)
                                            .frame(height: 2),
                                        alignment: .bottom
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else {
                Text(store.project.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(PremiereTheme.textSecondary)
                Spacer()
            }

            // Right Action Buttons
            HStack(spacing: 5) {
                Button {
                    store.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(store.undoStack.isEmpty ? PremiereTheme.textMuted : PremiereTheme.textPrimary)
                        .frame(width: 22, height: 22)
                }
                .disabled(store.undoStack.isEmpty)
                .buttonStyle(.plain)

                Button {
                    store.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(store.redoStack.isEmpty ? PremiereTheme.textMuted : PremiereTheme.textPrimary)
                        .frame(width: 22, height: 22)
                }
                .disabled(store.redoStack.isEmpty)
                .buttonStyle(.plain)

                if store.mode == .edit {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showLeftDock.toggle()
                        }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(showLeftDock ? PremiereTheme.premiereBlueLight : PremiereTheme.textSecondary)
                            .frame(width: 22, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(showLeftDock ? PremiereTheme.premiereBlue.opacity(0.18) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showInspector.toggle()
                        }
                    } label: {
                        Image(systemName: "sidebar.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(showInspector ? PremiereTheme.premiereBlueLight : PremiereTheme.textSecondary)
                            .frame(width: 22, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(showInspector ? PremiereTheme.premiereBlue.opacity(0.18) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }

                // Quick Export Icon Button (Premiere Pro style)
                Button {
                    store.mode = .exportMedia
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 10.5, weight: .bold))
                        Text("Export")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(PremiereTheme.premiereBlue)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(PremiereTheme.headerBackground)
        .overlay(
            Rectangle()
                .fill(PremiereTheme.divider)
                .frame(height: 1),
            alignment: .bottom
        )
    }
}
