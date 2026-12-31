import SwiftUI

/// Authentic Adobe Premiere Pro Dual-Channel Vertical Audio Loudness Meter (0 dB to -54 dB)
struct AudioMeterView: View {
    let leftLevel: Double
    let rightLevel: Double

    private let dbMarks: [String] = ["0", "-6", "-12", "-24", "-36", "-48"]

    var body: some View {
        VStack(spacing: 2) {
            Text("dB")
                .font(.system(size: 8, weight: .semibold, design: .monospaced))
                .foregroundColor(PremiereTheme.textMuted)
                .padding(.top, 3)

            GeometryReader { geo in
                HStack(spacing: 2) {
                    VStack {
                        ForEach(dbMarks, id: \.self) { mark in
                            Text(mark)
                                .font(.system(size: 7, weight: .medium, design: .monospaced))
                                .foregroundColor(PremiereTheme.textMuted)
                            if mark != dbMarks.last {
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .frame(width: 15)

                    meterBar(level: leftLevel, height: geo.size.height)
                    meterBar(level: rightLevel, height: geo.size.height)
                }
                .padding(.horizontal, 2)
            }

            HStack(spacing: 4) {
                Text("L").font(.system(size: 7.5, weight: .bold, design: .monospaced))
                Text("R").font(.system(size: 7.5, weight: .bold, design: .monospaced))
            }
            .foregroundColor(PremiereTheme.textSecondary)
            .padding(.bottom, 3)
        }
        .frame(width: 38)
        .background(PremiereTheme.headerBackground)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .overlay(
            RoundedRectangle(cornerRadius: 2)
                .stroke(PremiereTheme.divider, lineWidth: 1)
        )
    }

    private func meterBar(level: Double, height: CGFloat) -> some View {
        let clamped = max(0, min(1, level))
        let fillHeight = CGFloat(clamped) * height
        return ZStack(alignment: .bottom) {
            Rectangle()
                .fill(Color(hex: 0x101010))
                .frame(width: 6, height: height)

            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: PremiereTheme.meterGreen, location: 0.0),
                    .init(color: PremiereTheme.meterGreen, location: 0.65),
                    .init(color: PremiereTheme.meterYellow, location: 0.85),
                    .init(color: PremiereTheme.meterRed, location: 1.0)
                ]),
                startPoint: .bottom,
                endPoint: .top
            )
            .frame(width: 6, height: fillHeight)
            .animation(.linear(duration: 0.07), value: clamped)
        }
        .clipShape(RoundedRectangle(cornerRadius: 1))
    }
}
