import SwiftUI

/// Bottom-Left Premiere Pro Dock: Project Bin | Effects | Markers | History
struct ProjectBinView: View {
    @EnvironmentObject var store: EditorStore
    @State private var showPhotosPicker = false
    @State private var showFilesPicker = false
    @State private var isGridMode = true

    var body: some View {
        PremierePanelContainer(
            isFocused: store.focusedPanel == .projectBin,
            onFocus: { store.focusedPanel = .projectBin }
        ) {
            HStack(spacing: 0) {
                ForEach(BottomLeftTab.allCases) { tab in
                    PremiereTabItem(
                        title: tab.rawValue,
                        isActive: store.bottomLeftTab == tab
                    ) {
                        store.bottomLeftTab = tab
                        store.focusedPanel = .projectBin
                    }
                }
                Spacer()
            }
        } content: {
            switch store.bottomLeftTab {
            case .project:
                projectBinBody
            case .effects:
                EffectsQuickListView()
            case .markers:
                markersListBody
            case .history:
                historyListBody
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

    private var projectBinBody: some View {
        VStack(spacing: 0) {
            // Bin Action Toolbar
            HStack(spacing: 5) {
                Button {
                    showPhotosPicker = true
                } label: {
                    Label("Photos", systemImage: "photo.on.rectangle.angled")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(PremiereTheme.premiereBlue)
                        .cornerRadius(3)
                }
                .buttonStyle(.plain)

                Button {
                    showFilesPicker = true
                } label: {
                    Label("Files", systemImage: "folder")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(PremiereTheme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(PremiereTheme.panelElevated)
                        .cornerRadius(3)
                }
                .buttonStyle(.plain)

                // New Item menu (Premiere Pro "New Item" page icon!)
                Menu {
                    Button {
                        store.createSampleBarsAndTone()
                    } label: {
                        Label("SMPTE HD Color Bars", systemImage: "rectangle.split.3x1.fill")
                    }
                    Button {
                        store.addGraphicTitleAtPlayhead(text: "Lower Third Title", subtitle: "Adobe Premiere Style")
                    } label: {
                        Label("New Title / Essential Graphic", systemImage: "textformat")
                    }
                } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 11))
                        .foregroundColor(PremiereTheme.textPrimary)
                        .padding(4)
                        .background(PremiereTheme.panelElevated)
                        .cornerRadius(3)
                }

                Spacer()

                Button {
                    isGridMode.toggle()
                } label: {
                    Image(systemName: isGridMode ? "list.bullet" : "square.grid.2x2")
                        .font(.system(size: 10.5))
                        .foregroundColor(PremiereTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(PremiereTheme.headerBackground.opacity(0.6))

            if store.project.mediaAssets.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 20))
                        .foregroundColor(PremiereTheme.textMuted)
                    Text("Import media to start")
                        .font(PremiereTheme.labelFont)
                        .foregroundColor(PremiereTheme.textSecondary)

                    Button {
                        store.createSampleBarsAndTone()
                    } label: {
                        Text("+ Generate Test SMPTE Bars")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(PremiereTheme.premiereBlueLight)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(PremiereTheme.premiereBlue.opacity(0.16))
                            .cornerRadius(3)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
            } else {
                ScrollView {
                    if isGridMode {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
                            ForEach(store.project.mediaAssets) { item in
                                mediaGridCard(item)
                            }
                        }
                        .padding(6)
                    } else {
                        LazyVStack(spacing: 3) {
                            ForEach(store.project.mediaAssets) { item in
                                mediaListRow(item)
                            }
                        }
                        .padding(6)
                    }
                }
            }
        }
    }

    private func mediaGridCard(_ item: MediaAssetItem) -> some View {
        let isSelected = store.selectedMediaID == item.id
        return VStack(alignment: .leading, spacing: 3) {
            ZStack(alignment: .bottomTrailing) {
                if let thumb = store.thumbnails[item.id] {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 48)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(item.labelColor.bodyColor.opacity(0.4))
                        .frame(height: 48)
                        .overlay(
                            Image(systemName: item.kind == .audio ? "waveform" : "film")
                                .font(.system(size: 16))
                                .foregroundColor(.white.opacity(0.8))
                        )
                }

                // Append to Timeline quick `+` button
                Button {
                    store.appendMediaToTimeline(item)
                    store.showToast("Added \(item.name) to timeline")
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                        .shadow(radius: 2)
                }
                .buttonStyle(.plain)
                .padding(3)
            }
            .cornerRadius(2)

            HStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(item.labelColor.bodyColor)
                    .frame(width: 6, height: 6)
                Text(item.name)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(PremiereTheme.textPrimary)
                    .lineLimit(1)
            }

            Text(TimecodeFormatter.shortDuration(seconds: item.duration))
                .font(.system(size: 8.5, design: .monospaced))
                .foregroundColor(PremiereTheme.textMuted)
        }
        .padding(4)
        .background(isSelected ? PremiereTheme.premiereBlue.opacity(0.24) : PremiereTheme.headerBackground)
        .cornerRadius(3)
        .overlay(
            RoundedRectangle(cornerRadius: 3)
                .stroke(isSelected ? PremiereTheme.premiereBlue : PremiereTheme.subtleStroke, lineWidth: 1)
        )
        .onTapGesture {
            store.selectMediaForSourceMonitor(item)
            store.topLeftTab = .sourceMonitor
        }
    }

    private func mediaListRow(_ item: MediaAssetItem) -> some View {
        let isSelected = store.selectedMediaID == item.id
        return HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1)
                .fill(item.labelColor.bodyColor)
                .frame(width: 8, height: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(PremiereTheme.textPrimary)
                    .lineLimit(1)
                Text(item.resolutionLabel)
                    .font(.system(size: 8.5))
                    .foregroundColor(PremiereTheme.textMuted)
            }
            Spacer()
            Text(TimecodeFormatter.shortDuration(seconds: item.duration))
                .font(PremiereTheme.timecodeSmallFont)
                .foregroundColor(PremiereTheme.timecodeCyan)

            Button {
                store.appendMediaToTimeline(item)
            } label: {
                Image(systemName: "plus.square.fill")
                    .font(.system(size: 13))
                    .foregroundColor(PremiereTheme.premiereBlueLight)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(isSelected ? PremiereTheme.premiereBlue.opacity(0.24) : PremiereTheme.headerBackground)
        .cornerRadius(2)
        .onTapGesture {
            store.selectMediaForSourceMonitor(item)
            store.topLeftTab = .sourceMonitor
        }
    }

    private var markersListBody: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Sequence Markers (\(store.project.sequence.markers.count))")
                    .font(PremiereTheme.microFont)
                    .foregroundColor(PremiereTheme.textSecondary)
                Spacer()
                Button {
                    store.addMarkerAtPlayhead()
                } label: {
                    Text("+ Add (M)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(PremiereTheme.markerGreen)
                }
                .buttonStyle(.plain)
            }
            .padding(6)

            if store.project.sequence.markers.isEmpty {
                Spacer()
                Text("No markers yet. Tap + Add or M.")
                    .font(PremiereTheme.microFont)
                    .foregroundColor(PremiereTheme.textMuted)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(store.project.sequence.markers) { m in
                            Button {
                                store.seekProgram(to: m.time)
                            } label: {
                                HStack {
                                    Circle()
                                        .fill(PremiereTheme.markerGreen)
                                        .frame(width: 7, height: 7)
                                    Text(m.name)
                                        .font(PremiereTheme.labelFont)
                                        .foregroundColor(PremiereTheme.textPrimary)
                                    Spacer()
                                    Text(TimecodeFormatter.format(seconds: m.time, fps: store.project.sequence.fps))
                                        .font(PremiereTheme.timecodeSmallFont)
                                        .foregroundColor(PremiereTheme.timecodeCyan)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(PremiereTheme.headerBackground)
                                .cornerRadius(2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 6)
                }
            }
        }
    }

    private var historyListBody: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 3) {
                if store.undoStack.isEmpty {
                    Text("No edit history yet.")
                        .font(PremiereTheme.microFont)
                        .foregroundColor(PremiereTheme.textMuted)
                        .padding(10)
                } else {
                    ForEach(store.undoStack.reversed()) { entry in
                        HStack {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 9.5))
                                .foregroundColor(PremiereTheme.premiereBlueLight)
                            Text(entry.actionName)
                                .font(PremiereTheme.labelFont)
                                .foregroundColor(PremiereTheme.textPrimary)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(PremiereTheme.headerBackground)
                        .cornerRadius(2)
                    }
                }
            }
            .padding(6)
        }
    }
}
