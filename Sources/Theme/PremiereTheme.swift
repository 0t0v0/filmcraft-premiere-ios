import SwiftUI

/// Authentic Adobe Premiere Pro Dark Studio Color Palette & Typography
enum PremiereTheme {
    // MARK: - Studio Surfaces
    static let chromeBackground = Color(hex: 0x161616)      // Gutter & outer bezel
    static let headerBackground = Color(hex: 0x1D1D1D)      // Top bar & panel headers
    static let panelBackground = Color(hex: 0x232323)       // Docked panel interiors
    static let panelElevated = Color(hex: 0x2A2A2A)         // Toolbars, cards, inputs
    static let trackBackground = Color(hex: 0x1E1E1E)       // Timeline track lanes
    static let trackAltBackground = Color(hex: 0x212121)    // Alternate track lane tint
    static let monitorCanvas = Color(hex: 0x0D0D0D)         // Video canvas backdrop
    static let divider = Color(hex: 0x111111)               // Crisp panel seam
    static let subtleStroke = Color(hex: 0x353535)          // Control borders

    // MARK: - Premiere Pro Signature Accents
    static let premiereBlue = Color(hex: 0x2D8CEB)          // Focused panel border, playhead, target track
    static let premiereBlueLight = Color(hex: 0x4AA8FF)     // Active tabs, icons
    static let timecodeCyan = Color(hex: 0x389BFF)          // Classic Premiere SMPTE timecode readout
    static let premiereIndigo = Color(hex: 0x00005B)        // Pr app icon background
    static let premiereLavender = Color(hex: 0x9999FF)      // Pr app icon foreground

    // MARK: - Text Hierarchy
    static let textPrimary = Color(hex: 0xE6E6E6)
    static let textSecondary = Color(hex: 0x9E9E9E)
    static let textMuted = Color(hex: 0x6E6E6E)

    // MARK: - Status & Meters
    static let meterGreen = Color(hex: 0x2ECC71)
    static let meterYellow = Color(hex: 0xF1C40F)
    static let meterRed = Color(hex: 0xE74C3C)
    static let muteGreen = Color(hex: 0x4CAF50)
    static let soloAmber = Color(hex: 0xF5A623)
    static let recordRed = Color(hex: 0xE53935)
    static let markerGreen = Color(hex: 0x34C759)
    static let renderYellow = Color(hex: 0xD4AF37)

    // MARK: - Typography
    static let panelTitleFont = Font.system(size: 11, weight: .semibold)
    static let labelFont = Font.system(size: 10.5, weight: .medium)
    static let microFont = Font.system(size: 9.5, weight: .medium)
    static let timecodeFont = Font.system(size: 12, weight: .semibold, design: .monospaced)
    static let timecodeSmallFont = Font.system(size: 10, weight: .medium, design: .monospaced)
    static let monoNumeric = Font.system(size: 10.5, weight: .regular, design: .monospaced)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

/// SMPTE Timecode Formatter (HH:MM:SS:FF)
enum TimecodeFormatter {
    static func format(seconds: Double, fps: Double = 30.0) -> String {
        let clamped = max(0, seconds)
        let safeFPS = max(1.0, fps)
        let totalFrames = Int((clamped * safeFPS).rounded(.down))
        let fpsInt = Int(safeFPS.rounded())
        let frames = totalFrames % max(1, fpsInt)
        let totalSeconds = totalFrames / max(1, fpsInt)
        let secs = totalSeconds % 60
        let mins = (totalSeconds / 60) % 60
        let hours = totalSeconds / 3600
        return String(format: "%02d:%02d:%02d:%02d", hours, mins, secs, frames)
    }

    static func shortDuration(seconds: Double) -> String {
        let clamped = max(0, seconds)
        let mins = Int(clamped) / 60
        let secs = Int(clamped) % 60
        let tenths = Int((clamped - floor(clamped)) * 10)
        return String(format: "%02d:%02d.%d", mins, secs, tenths)
    }
}

/// Signature Premiere Pro Panel Container with active `#2D8CEB` focus outline
struct PremierePanelContainer<Header: View, Content: View>: View {
    let isFocused: Bool
    let onFocus: () -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            header()
                .frame(height: 26)
                .background(PremiereTheme.headerBackground)
                .overlay(
                    Rectangle()
                        .fill(PremiereTheme.divider)
                        .frame(height: 1),
                    alignment: .bottom
                )

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PremiereTheme.panelBackground)
        }
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .overlay(
            RoundedRectangle(cornerRadius: 2)
                .stroke(isFocused ? PremiereTheme.premiereBlue : PremiereTheme.divider, lineWidth: isFocused ? 1.5 : 1)
        )
        .contentShape(Rectangle())
        .simultaneousGesture(
            TapGesture().onEnded {
                onFocus()
            }
        )
    }
}

struct PremiereTabItem: View {
    let title: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Text(title)
                    .font(PremiereTheme.panelTitleFont)
                    .foregroundColor(isActive ? PremiereTheme.premiereBlueLight : PremiereTheme.textSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                Spacer(minLength: 0)
                Rectangle()
                    .fill(isActive ? PremiereTheme.premiereBlue : Color.clear)
                    .frame(height: 2)
            }
        }
        .buttonStyle(.plain)
    }
}
