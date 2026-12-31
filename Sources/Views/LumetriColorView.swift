import SwiftUI

/// Authentic Adobe Premiere Pro Lumetri Color Panel:
/// Basic Correction (LUT, Temp, Tint, Exposure, Contrast, Highlights, Shadows, Saturation),
/// Creative (Vibrance, Sharpen, Blur), Vignette, and Lumetri RGB Scope.
struct LumetriColorView: View {
    @EnvironmentObject var store: EditorStore
    @State private var basicExpanded = true
    @State private var creativeExpanded = true
    @State private var vignetteExpanded = false

    var body: some View {
        if let clip = store.selectedClip, clip.kind != .audio {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    // Mini Lumetri RGB Parade / Waveform visual scope
                    LumetriMiniScopeView(grade: clip.lumetri)
                        .frame(height: 52)
                        .padding(.horizontal, 8)
                        .padding(.top, 6)

                    // Basic Correction
                    lumetriHeader(title: "التصحيح الأساسي", expanded: $basicExpanded) {
                        store.updateSelectedClip { $0.lumetri = LumetriGrade() }
                        store.showToast("تمت إعادة ضبط ألوان Lumetri")
                    }

                    if basicExpanded {
                        VStack(spacing: 5) {
                            // Input LUT / Look Preset Picker
                            HStack {
                                Text("فلتر LUT")
                                    .font(PremiereTheme.microFont)
                                    .foregroundColor(PremiereTheme.textSecondary)
                                Spacer()
                                Menu {
                                    ForEach(FilmLUTPreset.allCases) { preset in
                                        Button(preset.arabicName) {
                                            store.updateSelectedClip { $0.lumetri.lutPreset = preset }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(clip.lumetri.lutPreset.arabicName)
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundColor(PremiereTheme.textPrimary)
                                            .lineLimit(1)
                                        Image(systemName: "chevron.up.chevron.down")
                                            .font(.system(size: 8))
                                            .foregroundColor(PremiereTheme.textSecondary)
                                    }
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(PremiereTheme.panelElevated)
                                    .cornerRadius(3)
                                }
                            }

                            lumetriSlider("الحرارة", value: binding(\.temperature), range: -100...100, unit: "")
                            lumetriSlider("الصبغة", value: binding(\.tint), range: -100...100, unit: "")
                            lumetriSlider("التعريض", value: binding(\.exposure), range: -3.0...3.0, unit: "EV", decimals: 2)
                            lumetriSlider("التباين", value: binding(\.contrast), range: -100...100, unit: "")
                            lumetriSlider("الإبرازات", value: binding(\.highlights), range: -100...100, unit: "")
                            lumetriSlider("الظلال", value: binding(\.shadows), range: -100...100, unit: "")
                            lumetriSlider("التشبع", value: binding(\.saturation), range: 0...200, unit: "%")
                        }
                        .padding(.horizontal, 8)
                    }

                    // Creative
                    lumetriHeader(title: "إبداعي", expanded: $creativeExpanded) {
                        store.updateSelectedClip {
                            $0.lumetri.vibrance = 0
                            $0.lumetri.sharpen = 0
                            $0.lumetri.blur = 0
                        }
                    }

                    if creativeExpanded {
                        VStack(spacing: 5) {
                            lumetriSlider("الحيوية", value: binding(\.vibrance), range: -100...100, unit: "")
                            lumetriSlider("الحدة", value: binding(\.sharpen), range: 0...100, unit: "")
                            lumetriSlider("التمويه", value: binding(\.blur), range: 0...30, unit: "px")
                        }
                        .padding(.horizontal, 8)
                    }

                    // Vignette
                    lumetriHeader(title: "التظليل الجانبي", expanded: $vignetteExpanded) {
                        store.updateSelectedClip { $0.lumetri.vignette = 0 }
                    }

                    if vignetteExpanded {
                        lumetriSlider("المقدار", value: binding(\.vignette), range: -5.0...5.0, unit: "", decimals: 1)
                            .padding(.horizontal, 8)
                    }

                    Spacer(minLength: 12)
                }
            }
        } else {
            VStack(spacing: 6) {
                Spacer()
                Image(systemName: "paintpalette")
                    .font(.system(size: 18))
                    .foregroundColor(PremiereTheme.textMuted)
                Text("ألوان Lumetri")
                    .font(PremiereTheme.panelTitleFont)
                    .foregroundColor(PremiereTheme.textSecondary)
                Text("اختر مقطع فيديو من التايملاين لتعديل ألوانه")
                    .font(PremiereTheme.microFont)
                    .foregroundColor(PremiereTheme.textMuted)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .padding(10)
        }
    }

    private func binding(_ keyPath: WritableKeyPath<LumetriGrade, Double>) -> Binding<Double> {
        Binding(
            get: { store.selectedClip?.lumetri[keyPath: keyPath] ?? 0 },
            set: { newVal in
                store.updateSelectedClip({ $0.lumetri[keyPath: keyPath] = newVal }, rebuildNow: false)
            }
        )
    }

    private func lumetriHeader(title: String, expanded: Binding<Bool>, onReset: @escaping () -> Void) -> some View {
        HStack {
            Button {
                expanded.wrappedValue.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8.5, weight: .bold))
                    Text(title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(PremiereTheme.textPrimary)
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Button("إعادة ضبط", action: onReset)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(PremiereTheme.premiereBlueLight)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(PremiereTheme.headerBackground)
    }

    private func lumetriSlider(
        _ label: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        unit: String,
        decimals: Int = 0
    ) -> some View {
        HStack(spacing: 5) {
            Text(label)
                .font(PremiereTheme.microFont)
                .foregroundColor(PremiereTheme.textSecondary)
                .frame(width: 54, alignment: .leading)

            Slider(value: value, in: range) { editing in
                if !editing {
                    store.saveAndRebuild(seekTo: store.currentTime)
                }
            }
            .tint(PremiereTheme.premiereBlue)

            Text(String(format: "%.\(decimals)f\(unit)", value.wrappedValue))
                .font(PremiereTheme.monoNumeric)
                .foregroundColor(PremiereTheme.timecodeCyan)
                .frame(width: 42, alignment: .trailing)
        }
    }
}

/// Interactive RGB Parade Scope visual reacting to live Lumetri Color parameters
struct LumetriMiniScopeView: View {
    let grade: LumetriGrade

    var body: some View {
        Canvas { ctx, size in
            // Scope gridlines (0, 25, 50, 75, 100 IRE)
            for i in 1..<4 {
                let y = size.height * CGFloat(i) / 4.0
                var grid = Path()
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(grid, with: .color(.white.opacity(0.08)), lineWidth: 0.7)
            }

            let expShift = grade.exposure * 0.14
            let tempShift = grade.temperature / 400.0
            let satScale = max(0.15, grade.saturation / 100.0)
            let third = size.width / 3.0

            let channels: [(Color, Double, Int)] = [
                (Color.red.opacity(0.75), 0.5 + expShift + tempShift, 0),
                (Color.green.opacity(0.75), 0.5 + expShift - (grade.tint / 500.0), 1),
                (Color.blue.opacity(0.75), 0.5 + expShift - tempShift, 2)
            ]

            for (color, baseLevel, idx) in channels {
                let xStart = CGFloat(idx) * third + 4
                let width = third - 8
                let steps = 18
                var path = Path()
                for s in 0..<steps {
                    let t = Double(s) / Double(steps - 1)
                    let wave = sin(t * .pi * 2.5 + Double(idx)) * 0.14 * satScale
                    let yNorm = max(0.08, min(0.92, baseLevel + wave))
                    let pt = CGPoint(x: xStart + CGFloat(t) * width, y: size.height * CGFloat(1.0 - yNorm))
                    if s == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                ctx.stroke(path, with: .color(color), lineWidth: 1.5)
            }
        }
        .background(Color(hex: 0x0C0C0C))
        .cornerRadius(3)
        .overlay(
            RoundedRectangle(cornerRadius: 3)
                .stroke(PremiereTheme.subtleStroke, lineWidth: 1)
        )
    }
}
