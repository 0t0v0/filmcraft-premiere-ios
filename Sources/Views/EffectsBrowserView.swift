import SwiftUI

/// Right-side Premiere Pro Inspector Panel switching between:
/// Lumetri Color | Effects | Essential Sound | Graphics & Text
struct RightInspectorView: View {
    @EnvironmentObject var store: EditorStore

    var body: some View {
        PremierePanelContainer(
            isFocused: store.focusedPanel == .inspector,
            onFocus: { store.focusedPanel = .inspector }
        ) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(RightInspectorTab.allCases) { tab in
                        PremiereTabItem(
                            title: tab.rawValue,
                            isActive: store.rightInspectorTab == tab
                        ) {
                            store.rightInspectorTab = tab
                            store.focusedPanel = .inspector
                        }
                    }
                }
            }
        } content: {
            switch store.rightInspectorTab {
            case .lumetriColor:
                LumetriColorView()
            case .effects:
                EffectsQuickListView()
            case .essentialSound:
                EssentialSoundView()
            case .graphics:
                EssentialGraphicsView()
            }
        }
    }
}

/// Video Transitions & Video Effects Browser (tap to apply directly to selected clip)
struct EffectsQuickListView: View {
    @EnvironmentObject var store: EditorStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                groupTitle("انتقالات الفيديو (دخول وخروج)", icon: "rectangle.on.rectangle.angled")

                ForEach(VideoTransitionType.allCases) { trans in
                    HStack {
                        Text(trans.arabicName)
                            .font(PremiereTheme.labelFont)
                            .foregroundColor(PremiereTheme.textPrimary)
                        Spacer()
                        Button("دخول") {
                            store.updateSelectedClip {
                                $0.transitionIn = trans
                                $0.transitionInDuration = 0.5
                            }
                            store.showToast("انتقال الدخول: \(trans.arabicName)")
                        }
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(PremiereTheme.panelElevated)
                        .foregroundColor(PremiereTheme.premiereBlueLight)
                        .cornerRadius(2)
                        .buttonStyle(.plain)

                        Button("خروج") {
                            store.updateSelectedClip {
                                $0.transitionOut = trans
                                $0.transitionOutDuration = 0.5
                            }
                            store.showToast("انتقال الخروج: \(trans.arabicName)")
                        }
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(PremiereTheme.panelElevated)
                        .foregroundColor(PremiereTheme.premiereBlueLight)
                        .cornerRadius(2)
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PremiereTheme.headerBackground)
                    .cornerRadius(3)
                }

                groupTitle("فلاتر الألوان السينمائية", icon: "sparkles")

                ForEach(FilmLUTPreset.allCases) { preset in
                    Button {
                        store.updateSelectedClip { $0.lumetri.lutPreset = preset }
                        store.showToast("تم تطبيق: \(preset.arabicName)")
                    } label: {
                        HStack {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 10))
                                .foregroundColor(PremiereTheme.premiereLavender)
                            Text(preset.arabicName)
                                .font(PremiereTheme.labelFont)
                                .foregroundColor(PremiereTheme.textPrimary)
                            Spacer()
                            if store.selectedClip?.lumetri.lutPreset == preset {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(PremiereTheme.premiereBlueLight)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PremiereTheme.headerBackground)
                        .cornerRadius(3)
                    }
                    .buttonStyle(.plain)
                }

                groupTitle("مؤثرات سريعة", icon: "camera.filters")

                HStack(spacing: 6) {
                    quickEffectBtn("تمويه ضبابي") {
                        store.updateSelectedClip { $0.lumetri.blur = ($0.lumetri.blur > 0 ? 0 : 8.0) }
                    }
                    quickEffectBtn("حدة واضحة") {
                        store.updateSelectedClip { $0.lumetri.sharpen = ($0.lumetri.sharpen > 0 ? 0 : 55.0) }
                    }
                    quickEffectBtn("إطار سينمائي") {
                        store.updateSelectedClip { $0.lumetri.vignette = ($0.lumetri.vignette != 0 ? 0 : 2.2) }
                    }
                }
            }
            .padding(8)
        }
    }

    private func groupTitle(_ text: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .foregroundColor(PremiereTheme.premiereBlueLight)
            Text(text)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(PremiereTheme.textSecondary)
        }
        .padding(.top, 2)
    }

    private func quickEffectBtn(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(PremiereTheme.textPrimary)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(PremiereTheme.panelElevated)
                .cornerRadius(3)
        }
        .buttonStyle(.plain)
    }
}

/// Essential Sound Panel (Dialogue / Music / SFX quick gain presets + Track Faders)
struct EssentialSoundView: View {
    @EnvironmentObject var store: EditorStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("تحديد نوع الصوت")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(PremiereTheme.textSecondary)

                HStack(spacing: 5) {
                    audioPresetButton("حوار", icon: "mic.fill", gain: 1.25)
                    audioPresetButton("موسيقى", icon: "music.note", gain: 0.45)
                    audioPresetButton("مؤثرات", icon: "bolt.fill", gain: 0.90)
                }

                Divider().background(PremiereTheme.subtleStroke)

                Text("مازج مسارات الصوت")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(PremiereTheme.textSecondary)

                ForEach(store.project.sequence.audioTracksAscending) { track in
                    VStack(spacing: 4) {
                        HStack {
                            Text(track.name)
                                .font(PremiereTheme.panelTitleFont)
                                .foregroundColor(PremiereTheme.premiereBlueLight)
                            Spacer()
                            Text(String(format: "%+.1f dB", track.volumeDB))
                                .font(PremiereTheme.monoNumeric)
                                .foregroundColor(PremiereTheme.timecodeCyan)
                        }
                        Slider(
                            value: Binding(
                                get: { track.volumeDB },
                                set: { v in store.updateTrack(track.id) { $0.volumeDB = v } }
                            ),
                            in: -48...6
                        )
                        .tint(PremiereTheme.premiereBlue)
                    }
                    .padding(6)
                    .background(PremiereTheme.headerBackground)
                    .cornerRadius(3)
                }
            }
            .padding(8)
        }
    }

    private func audioPresetButton(_ title: String, icon: String, gain: Double) -> some View {
        Button {
            store.updateSelectedClip { $0.volume = gain }
            store.showToast("نمط الصوت: \(title) (\(Int(gain * 100))%)")
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundColor(PremiereTheme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(PremiereTheme.headerBackground)
            .cornerRadius(4)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(PremiereTheme.subtleStroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

/// Essential Graphics / Titles & Captions Inspector
struct EssentialGraphicsView: View {
    @EnvironmentObject var store: EditorStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    store.addGraphicTitleAtPlayhead(text: "عنوان بريمير", subtitle: "فيلم كرافت برو")
                } label: {
                    Label("عنوان جديد عند مؤشر التشغيل", systemImage: "plus.rectangle.on.rectangle")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(PremiereTheme.premiereBlue)
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)

                if let clip = store.selectedClip, clip.kind == .graphic, let style = clip.graphic {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("نص العنوان الرئيسي")
                            .font(PremiereTheme.microFont)
                            .foregroundColor(PremiereTheme.textSecondary)

                        TextField("اكتب العنوان هنا", text: Binding(
                            get: { style.text },
                            set: { txt in
                                store.updateSelectedClip {
                                    $0.graphic?.text = txt
                                    $0.name = txt.isEmpty ? "نص" : txt
                                }
                            }
                        ))
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(6)
                        .background(PremiereTheme.headerBackground)
                        .cornerRadius(3)

                        Text("العنوان الفرعي (اختياري)")
                            .font(PremiereTheme.microFont)
                            .foregroundColor(PremiereTheme.textSecondary)

                        TextField("نص فرعي اختياري", text: Binding(
                            get: { style.subtitle },
                            set: { sub in
                                store.updateSelectedClip { $0.graphic?.subtitle = sub }
                            }
                        ))
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .padding(6)
                        .background(PremiereTheme.headerBackground)
                        .cornerRadius(3)

                        HStack {
                            Text("حجم الخط")
                                .font(PremiereTheme.microFont)
                                .foregroundColor(PremiereTheme.textSecondary)
                            Slider(
                                value: Binding(
                                    get: { style.fontSize },
                                    set: { sz in store.updateSelectedClip({ $0.graphic?.fontSize = sz }, rebuildNow: false) }
                                ),
                                in: 28...140
                            ) { editing in
                                if !editing { store.saveAndRebuild() }
                            }
                            .tint(PremiereTheme.premiereBlue)
                            Text("\(Int(style.fontSize))")
                                .font(PremiereTheme.monoNumeric)
                                .foregroundColor(PremiereTheme.timecodeCyan)
                        }

                        HStack {
                            Text("الموضع العمودي")
                                .font(PremiereTheme.microFont)
                                .foregroundColor(PremiereTheme.textSecondary)
                            Slider(
                                value: Binding(
                                    get: { style.verticalPosition },
                                    set: { p in store.updateSelectedClip({ $0.graphic?.verticalPosition = p }, rebuildNow: false) }
                                ),
                                in: 0.15...0.88
                            ) { editing in
                                if !editing { store.saveAndRebuild() }
                            }
                            .tint(PremiereTheme.premiereBlue)
                            Text("\(Int(style.verticalPosition * 100))%")
                                .font(PremiereTheme.monoNumeric)
                                .foregroundColor(PremiereTheme.timecodeCyan)
                        }

                        HStack {
                            Text("شفافية الخلفية")
                                .font(PremiereTheme.microFont)
                                .foregroundColor(PremiereTheme.textSecondary)
                            Slider(
                                value: Binding(
                                    get: { style.backgroundOpacity },
                                    set: { op in store.updateSelectedClip({ $0.graphic?.backgroundOpacity = op }, rebuildNow: false) }
                                ),
                                in: 0...1
                            ) { editing in
                                if !editing { store.saveAndRebuild() }
                            }
                            .tint(PremiereTheme.premiereBlue)
                            Text("\(Int(style.backgroundOpacity * 100))%")
                                .font(PremiereTheme.monoNumeric)
                                .foregroundColor(PremiereTheme.timecodeCyan)
                        }
                    }
                    .padding(6)
                    .background(PremiereTheme.panelElevated.opacity(0.45))
                    .cornerRadius(4)
                } else {
                    Text("اضغط الزر أعلاه أو أداة النص (T) لإضافة عنوان على المسار V2 ثم حدده لتعديل الخط والخلفية والموضع.")
                        .font(PremiereTheme.microFont)
                        .foregroundColor(PremiereTheme.textMuted)
                }
            }
            .padding(8)
        }
    }
}
