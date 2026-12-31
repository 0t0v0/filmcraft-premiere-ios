import SwiftUI

enum EditorMode: String, CaseIterable, Identifiable {
    case importMedia = "Import"
    case edit = "Edit"
    case exportMedia = "Export"

    var id: String { rawValue }
}

enum PremiereWorkspace: String, CaseIterable, Identifiable {
    case assembly = "Assembly"
    case editing = "Editing"
    case color = "Color"
    case effects = "Effects"
    case audio = "Audio"
    case captions = "Captions"

    var id: String { rawValue }
}

enum PremiereTool: String, CaseIterable, Identifiable {
    case selection = "V"
    case trackSelectForward = "A"
    case rippleEdit = "B"
    case rollingEdit = "N"
    case rateStretch = "R"
    case razor = "C"
    case slip = "Y"
    case pen = "P"
    case hand = "H"
    case type = "T"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .selection: return "Selection Tool (V)"
        case .trackSelectForward: return "Track Select Forward (A)"
        case .rippleEdit: return "Ripple Edit (B)"
        case .rollingEdit: return "Rolling Edit (N)"
        case .rateStretch: return "Rate Stretch (R)"
        case .razor: return "Razor Tool (C)"
        case .slip: return "Slip Tool (Y)"
        case .pen: return "Pen Tool (P)"
        case .hand: return "Hand Tool (H)"
        case .type: return "Type Tool (T)"
        }
    }

    var systemIcon: String {
        switch self {
        case .selection: return "cursorarrow"
        case .trackSelectForward: return "arrow.right.to.line"
        case .rippleEdit: return "arrow.left.and.right.square"
        case .rollingEdit: return "arrow.left.arrow.right"
        case .rateStretch: return "gauge.with.dots.needle.67percent"
        case .razor: return "scissors"
        case .slip: return "rectangle.lefthalf.inset.filled.arrow.left"
        case .pen: return "pencil.tip"
        case .hand: return "hand.raised"
        case .type: return "textformat"
        }
    }
}

enum FocusedPanel: String {
    case source
    case program
    case projectBin
    case timeline
    case inspector
}

enum TopLeftTab: String, CaseIterable, Identifiable {
    case sourceMonitor = "Source"
    case effectControls = "Effect Controls"
    case audioClipMixer = "Audio Clip Mixer"

    var id: String { rawValue }
}

enum BottomLeftTab: String, CaseIterable, Identifiable {
    case project = "Project"
    case effects = "Effects"
    case markers = "Markers"
    case history = "History"

    var id: String { rawValue }
}

enum RightInspectorTab: String, CaseIterable, Identifiable {
    case lumetriColor = "Lumetri Color"
    case effects = "Effects"
    case essentialSound = "Essential Sound"
    case graphics = "Graphics & Text"

    var id: String { rawValue }
}

enum ClipLabelColor: String, CaseIterable, Codable, Identifiable {
    case iris = "Iris"
    case cerulean = "Cerulean"
    case caribbean = "Caribbean"
    case violet = "Violet"
    case magenta = "Magenta"
    case mango = "Mango"
    case rose = "Rose"
    case forest = "Forest"

    var id: String { rawValue }

    var bodyColor: Color {
        switch self {
        case .iris: return Color(hex: 0x4E7CB2)
        case .cerulean: return Color(hex: 0x3D85B8)
        case .caribbean: return Color(hex: 0x348A70)
        case .violet: return Color(hex: 0x7A5BB5)
        case .magenta: return Color(hex: 0xB04B79)
        case .mango: return Color(hex: 0xC27D38)
        case .rose: return Color(hex: 0xB85858)
        case .forest: return Color(hex: 0x4C8C4A)
        }
    }

    var headerColor: Color {
        switch self {
        case .iris: return Color(hex: 0x6F9ED6)
        case .cerulean: return Color(hex: 0x5CA8DC)
        case .caribbean: return Color(hex: 0x4EAE91)
        case .violet: return Color(hex: 0x9C7DD9)
        case .magenta: return Color(hex: 0xD46A99)
        case .mango: return Color(hex: 0xE09C55)
        case .rose: return Color(hex: 0xD97878)
        case .forest: return Color(hex: 0x6BAE68)
        }
    }
}

enum VideoTransitionType: String, CaseIterable, Codable, Identifiable {
    case none = "None"
    case crossDissolve = "Cross Dissolve"
    case dipToBlack = "Dip to Black"
    case dipToWhite = "Dip to White"

    var id: String { rawValue }
}

enum FilmLUTPreset: String, CaseIterable, Codable, Identifiable {
    case none = "None (Rec.709)"
    case cinematicTealOrange = "SL Gold Teal & Orange"
    case kodakFilm = "Kodak 2383 Warm"
    case monochromeNoir = "SL Noir B&W"
    case vintageChrome = "Cine Chrome 1978"
    case bleachBypass = "Bleach Bypass"
    case coolCyber = "Blue Steel"

    var id: String { rawValue }
}

enum ExportFormatPreset: String, CaseIterable, Identifiable {
    case matchSourceHigh = "Match Source - High Bitrate (1080p)"
    case uhd4K = "4K Ultra HD (3840x2160)"
    case fullHD1080 = "YouTube 1080p Full HD"
    case verticalSocial = "Social Vertical 9:16 (1080x1920)"
    case hd720Fast = "HD 720p Fast Export"

    var id: String { rawValue }

    var resolution: CGSize {
        switch self {
        case .matchSourceHigh, .fullHD1080: return CGSize(width: 1920, height: 1080)
        case .uhd4K: return CGSize(width: 3840, height: 2160)
        case .verticalSocial: return CGSize(width: 1080, height: 1920)
        case .hd720Fast: return CGSize(width: 1280, height: 720)
        }
    }
}

enum ExportContainerFormat: String, CaseIterable, Identifiable {
    case mp4H264 = "H.264 (.mp4)"
    case movHEVC = "HEVC H.265 (.mov)"
    case movQuickTime = "QuickTime (.mov)"

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .mp4H264: return "mp4"
        case .movHEVC, .movQuickTime: return "mov"
        }
    }
}
