import SwiftUI

/// Authentic Adobe Premiere Pro Export Mode Workspace:
/// Settings sidebar (File Name, Preset, Format H.264/HEVC, FPS) + Sequence Preview + Live Progress + Save to Photos / Share.
struct ExportModeView: View {
    @EnvironmentObject var store: EditorStore
    @ObservedObject var exporter: VideoExportEngine

    @State private var fileName: String = "فيديو_بريمير_01"
    @State private var selectedPreset: ExportFormatPreset = .fullHD1080
    @State private var selectedContainer: ExportContainerFormat = .mp4H264
    @State private var selectedFPS: Double = 30.0
    @State private var showShareSheet = false

    var body: some View {
        HStack(spacing: 0) {
            // Left Export Settings Column (Authentic Premiere Pro Export Panel)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("إعدادات التصدير")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(PremiereTheme.textSecondary)

                    // File Name
                    VStack(alignment: .leading, spacing: 3) {
                        Text("اسم الملف")
                            .font(PremiereTheme.microFont)
                            .foregroundColor(PremiereTheme.textSecondary)
                        TextField("اسم الفيديو الناتج", text: $fileName)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11.5))
                            .padding(7)
                            .background(PremiereTheme.panelElevated)
                            .cornerRadius(4)
                    }

                    // Preset Picker
                    VStack(alignment: .leading, spacing: 3) {
                        Text("الجودة والدقة")
                            .font(PremiereTheme.microFont)
                            .foregroundColor(PremiereTheme.textSecondary)
                        Picker("الجودة والدقة", selection: $selectedPreset) {
                            ForEach(ExportFormatPreset.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(4)
                        .background(PremiereTheme.panelElevated)
                        .cornerRadius(4)
                    }

                    // Format Picker
                    VStack(alignment: .leading, spacing: 3) {
                        Text("الصيغة")
                            .font(PremiereTheme.microFont)
                            .foregroundColor(PremiereTheme.textSecondary)
                        Picker("الصيغة", selection: $selectedContainer) {
                            ForEach(ExportContainerFormat.allCases) { c in
                                Text(c.rawValue).tag(c)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(4)
                        .background(PremiereTheme.panelElevated)
                        .cornerRadius(4)
                    }

                    // Frame Rate Picker
                    VStack(alignment: .leading, spacing: 3) {
                        Text("معدل الإطارات")
                            .font(PremiereTheme.microFont)
                            .foregroundColor(PremiereTheme.textSecondary)
                        HStack(spacing: 6) {
                            ForEach([24.0, 30.0, 60.0], id: \.self) { fpsVal in
                                Button {
                                    selectedFPS = fpsVal
                                } label: {
                                    Text("\(Int(fpsVal)) إطار")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(selectedFPS == fpsVal ? .white : PremiereTheme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(selectedFPS == fpsVal ? PremiereTheme.premiereBlue : PremiereTheme.panelElevated)
                                        .cornerRadius(4)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider().background(PremiereTheme.subtleStroke)

                    // Summary Box
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ملخص التصدير")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(PremiereTheme.textMuted)
                        summaryRow("الإخراج", "\(Int(selectedPreset.resolution.width))×\(Int(selectedPreset.resolution.height)) • \(Int(selectedFPS)) إطار")
                        summaryRow("المدة", TimecodeFormatter.format(seconds: store.project.sequence.duration, fps: selectedFPS))
                        summaryRow("المقاطع", "\(store.project.sequence.clips.count) مقطع")
                        summaryRow("الصيغة", selectedContainer.rawValue)
                    }
                    .padding(8)
                    .background(PremiereTheme.chromeBackground)
                    .cornerRadius(4)

                    // Export Trigger Button
                    if exporter.isExporting {
                        VStack(spacing: 6) {
                            ProgressView(value: exporter.progress)
                                .tint(PremiereTheme.premiereBlue)
                            HStack {
                                Text(exporter.statusMessage)
                                    .font(PremiereTheme.microFont)
                                    .foregroundColor(PremiereTheme.textSecondary)
                                Spacer()
                                Text("\(Int(exporter.progress * 100))%")
                                    .font(PremiereTheme.monoNumeric)
                                    .foregroundColor(PremiereTheme.timecodeCyan)
                            }
                            Button("إلغاء التصدير") {
                                exporter.cancelExport()
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(PremiereTheme.recordRed)
                            .buttonStyle(.plain)
                        }
                    } else {
                        Button {
                            exporter.export(
                                project: store.project,
                                fileName: fileName,
                                preset: selectedPreset,
                                container: selectedContainer,
                                fps: selectedFPS
                            )
                        } label: {
                            HStack {
                                Image(systemName: "square.and.arrow.up.fill")
                                Text("تصدير الفيديو")
                            }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(PremiereTheme.premiereBlue)
                            .cornerRadius(5)
                        }
                        .buttonStyle(.plain)
                    }

                    if let err = exporter.errorMessage {
                        Text(err)
                            .font(PremiereTheme.microFont)
                            .foregroundColor(PremiereTheme.recordRed)
                    }

                    if exporter.exportedFileURL != nil {
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(PremiereTheme.meterGreen)
                                Text(exporter.statusMessage)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(PremiereTheme.meterGreen)
                            }

                            HStack(spacing: 8) {
                                Button {
                                    exporter.saveToPhotoLibrary()
                                } label: {
                                    Label(exporter.savedToPhotosSuccess ? "تم الحفظ!" : "حفظ في الصور", systemImage: "square.and.arrow.down")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(PremiereTheme.muteGreen)
                                        .cornerRadius(4)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    showShareSheet = true
                                } label: {
                                    Label("مشاركة", systemImage: "square.and.arrow.up")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(PremiereTheme.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(PremiereTheme.panelElevated)
                                        .cornerRadius(4)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(8)
                        .background(PremiereTheme.chromeBackground)
                        .cornerRadius(5)
                    }
                }
                .padding(12)
            }
            .frame(width: 280)
            .background(PremiereTheme.headerBackground)

            Divider().background(PremiereTheme.divider)

            // Right Live Export Preview Monitor
            VStack(spacing: 0) {
                ZStack {
                    PremiereTheme.monitorCanvas
                    AVPlayerLayerView(player: store.programPlayer)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack {
                    Text(TimecodeFormatter.format(seconds: store.currentTime, fps: selectedFPS))
                        .font(PremiereTheme.timecodeFont)
                        .foregroundColor(PremiereTheme.timecodeCyan)
                    Spacer()
                    Button {
                        store.toggleProgramPlayback()
                    } label: {
                        Image(systemName: store.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 13))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(PremiereTheme.panelElevated)
                            .cornerRadius(3)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text("\(Int(selectedPreset.resolution.width))×\(Int(selectedPreset.resolution.height))")
                        .font(PremiereTheme.monoNumeric)
                        .foregroundColor(PremiereTheme.textSecondary)
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(PremiereTheme.headerBackground)
            }
        }
        .background(PremiereTheme.panelBackground)
        .sheet(isPresented: $showShareSheet) {
            if let url = exporter.exportedFileURL {
                ShareSheetView(items: [url])
            }
        }
    }

    private func summaryRow(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k)
                .font(PremiereTheme.microFont)
                .foregroundColor(PremiereTheme.textMuted)
            Spacer()
            Text(v)
                .font(PremiereTheme.monoNumeric)
                .foregroundColor(PremiereTheme.textPrimary)
        }
    }
}
