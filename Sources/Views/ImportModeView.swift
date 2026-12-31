import SwiftUI

/// Premiere Pro Import Mode Workspace (Import from Photos, Files, or Studio Generators)
struct ImportModeView: View {
    @EnvironmentObject var store: EditorStore
    @State private var showPhotosPicker = false
    @State private var showFilesPicker = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                // Left Source Locations Sidebar (Premiere Pro Import Style)
                VStack(alignment: .leading, spacing: 8) {
                    Text("مصادر الوسائط")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(PremiereTheme.textMuted)
                        .padding(.top, 8)

                    importSourceRow(title: "مكتبة صور الآيفون", icon: "photo.on.rectangle.angled", color: PremiereTheme.premiereBlue) {
                        showPhotosPicker = true
                    }

                    importSourceRow(title: "تطبيق الملفات (MP4, MOV, WAV, MP3)", icon: "folder.fill", color: PremiereTheme.premiereLavender) {
                        showFilesPicker = true
                    }

                    Divider().background(PremiereTheme.subtleStroke)

                    Text("أدوات الاستوديو")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(PremiereTheme.textMuted)

                    importSourceRow(title: "ألوان اختبار HD (6 ثوانٍ)", icon: "rectangle.split.3x1.fill", color: PremiereTheme.renderYellow) {
                        store.createSampleBarsAndTone()
                        store.mode = .edit
                    }

                    importSourceRow(title: "عنوان جرافيك جديد", icon: "textformat", color: Color(hex: 0xB04B79)) {
                        store.addGraphicTitleAtPlayhead(text: "فيلم كرافت برو", subtitle: "واجهة بريمير الأصلية")
                        store.mode = .edit
                    }

                    Spacer()

                    Button {
                        store.mode = .edit
                    } label: {
                        Text("العودة إلى مساحة التحرير")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(PremiereTheme.premiereBlue)
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 8)
                }
                .padding(.horizontal, 10)
                .frame(width: 230)
                .background(PremiereTheme.headerBackground)

                // Right Imported Media Preview Grid
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("وسائط المشروع (\(store.project.mediaAssets.count) عنصر)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PremiereTheme.textPrimary)
                        Spacer()
                        Text("اضغط على أي عنصر لإضافته للتايملاين")
                            .font(PremiereTheme.microFont)
                            .foregroundColor(PremiereTheme.textSecondary)
                    }
                    .padding(.top, 10)

                    if store.project.mediaAssets.isEmpty {
                        Spacer()
                        VStack(spacing: 10) {
                            Image(systemName: "film.stack")
                                .font(.system(size: 32))
                                .foregroundColor(PremiereTheme.textMuted)
                            Text("لا توجد وسائط مستوردة بعد")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PremiereTheme.textSecondary)
                            Text("اختر مكتبة صور الآيفون أو تطبيق الملفات لإدخال الفيديوهات أو الصور أو الصوتيات إلى مشروعك.")
                                .font(PremiereTheme.labelFont)
                                .foregroundColor(PremiereTheme.textMuted)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 320)
                        }
                        .frame(maxWidth: .infinity)
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                                ForEach(store.project.mediaAssets) { item in
                                    VStack(alignment: .leading, spacing: 4) {
                                        if let img = store.thumbnails[item.id] {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(height: 68)
                                                .clipped()
                                        } else {
                                            Rectangle()
                                                .fill(item.labelColor.bodyColor.opacity(0.45))
                                                .frame(height: 68)
                                                .overlay(
                                                    Image(systemName: item.kind == .audio ? "waveform" : "film")
                                                        .font(.system(size: 20))
                                                        .foregroundColor(.white)
                                                )
                                        }

                                        Text(item.name)
                                            .font(PremiereTheme.labelFont)
                                            .foregroundColor(PremiereTheme.textPrimary)
                                            .lineLimit(1)

                                        HStack {
                                            Text(item.resolutionLabel)
                                                .font(.system(size: 8.5))
                                                .foregroundColor(PremiereTheme.textMuted)
                                                .lineLimit(1)
                                            Spacer()
                                            Text(TimecodeFormatter.shortDuration(seconds: item.duration))
                                                .font(PremiereTheme.timecodeSmallFont)
                                                .foregroundColor(PremiereTheme.timecodeCyan)
                                        }
                                    }
                                    .padding(6)
                                    .background(PremiereTheme.headerBackground)
                                    .cornerRadius(4)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4)
                                            .stroke(PremiereTheme.subtleStroke, lineWidth: 1)
                                    )
                                    .onTapGesture {
                                        store.appendMediaToTimeline(item)
                                        store.mode = .edit
                                    }
                                }
                            }
                            .padding(.bottom, 12)
                        }
                    }
                }
                .padding(.trailing, 12)
            }
        }
        .background(PremiereTheme.panelBackground)
        .sheet(isPresented: $showPhotosPicker) {
            MediaPhotosPicker(
                onStartLoading: { count in
                    store.beginImporting(count: count)
                },
                onPicked: { urls in
                    store.importMedia(from: urls, autoAddToTimeline: true)
                    store.mode = .edit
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
                    store.mode = .edit
                }
            )
        }
    }

    private func importSourceRow(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundColor(color)
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(PremiereTheme.textPrimary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(PremiereTheme.panelElevated)
            .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }
}
