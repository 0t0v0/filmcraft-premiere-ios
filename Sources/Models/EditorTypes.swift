import SwiftUI

enum EditorMode: String, CaseIterable, Identifiable {
    case importMedia = "استيراد"
    case edit = "تحرير"
    case exportMedia = "تصدير"

    var id: String { rawValue }
}

enum PremiereWorkspace: String, CaseIterable, Identifiable {
    case assembly = "التجميع"
    case editing = "التحرير"
    case color = "الألوان"
    case effects = "المؤثرات"
    case audio = "الصوت"
    case captions = "النصوص"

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
        case .selection: return "أداة التحديد (V)"
        case .trackSelectForward: return "تحديد المسار للأمام (A)"
        case .rippleEdit: return "التشذيب المتتابع (B)"
        case .rollingEdit: return "التشذيب الدائري (N)"
        case .rateStretch: return "تغيير السرعة (R)"
        case .razor: return "أداة القص - الموس (C)"
        case .slip: return "أداة الانزلاق (Y)"
        case .pen: return "أداة القلم (P)"
        case .hand: return "أداة اليد (H)"
        case .type: return "أداة النص (T)"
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
    case sourceMonitor = "المصدر"
    case effectControls = "التحكم بالمؤثرات"
    case audioClipMixer = "مازج الصوت"

    var id: String { rawValue }
}

enum BottomLeftTab: String, CaseIterable, Identifiable {
    case project = "المشروع"
    case effects = "المؤثرات"
    case markers = "العلامات"
    case history = "السجل"

    var id: String { rawValue }
}

enum RightInspectorTab: String, CaseIterable, Identifiable {
    case lumetriColor = "ألوان Lumetri"
    case effects = "المؤثرات"
    case essentialSound = "الصوت الأساسي"
    case graphics = "النصوص والجرافيك"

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

    var arabicName: String {
        switch self {
        case .iris: return "أزرق نيلي"
        case .cerulean: return "سماوي"
        case .caribbean: return "أخضر مائي"
        case .violet: return "بنفسجي"
        case .magenta: return "وردي أرجواني"
        case .mango: return "برتقالي ذهبي"
        case .rose: return "أحمر وردي"
        case .forest: return "أخضر غامق"
        }
    }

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

    var arabicName: String {
        switch self {
        case .none: return "بدون انتقال"
        case .crossDissolve: return "تلاشي متداخل"
        case .dipToBlack: return "تلاشي للأسود"
        case .dipToWhite: return "تلاشي للأبيض"
        }
    }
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

    var arabicName: String {
        switch self {
        case .none: return "بدون فلتر (Rec.709)"
        case .cinematicTealOrange: return "سينمائي ذهبي وأزرق"
        case .kodakFilm: return "فيلم كوداك دافئ"
        case .monochromeNoir: return "أبيض وأسود سينمائي"
        case .vintageChrome: return "كروم كلاسيكي 1978"
        case .bleachBypass: return "تباين سينمائي قوي"
        case .coolCyber: return "أزرق فولاذي"
        }
    }
}

enum ExportFormatPreset: String, CaseIterable, Identifiable {
    case matchSourceHigh = "مطابق للمصدر - جودة عالية (1080p)"
    case uhd4K = "4K فائق الدقة (3840×2160)"
    case fullHD1080 = "يوتيوب 1080p Full HD"
    case verticalSocial = "عمودي 9:16 تيك توك وريلز (1080×1920)"
    case hd720Fast = "HD 720p تصدير سريع"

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
