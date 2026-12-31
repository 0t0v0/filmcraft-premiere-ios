import Foundation
import CoreGraphics

enum MediaKind: String, Codable {
    case video
    case audio
    case image
    case graphic
}

struct MediaAssetItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var relativePath: String   // Stored under Documents/FilmCraftMedia/
    var kind: MediaKind
    var duration: Double
    var width: Double
    var height: Double
    var fps: Double
    var hasAudio: Bool
    var labelColor: ClipLabelColor
    var createdAt: Date = Date()

    var resolutionLabel: String {
        if kind == .audio { return "48 kHz Audio" }
        if kind == .graphic { return "Essential Graphic" }
        return "\(Int(width))×\(Int(height)) • \(Int(fps.rounded()))fps"
    }
}

struct MotionTransform: Codable, Equatable {
    var positionX: Double = 0.0   // normalized offset (-1.0 ... 1.0)
    var positionY: Double = 0.0
    var scale: Double = 100.0     // percentage (10 ... 400)
    var rotation: Double = 0.0    // degrees (-180 ... 180)
    var opacity: Double = 100.0   // percentage (0 ... 100)

    var isDefault: Bool {
        positionX == 0 && positionY == 0 && scale == 100 && rotation == 0 && opacity == 100
    }
}

struct LumetriGrade: Codable, Equatable {
    var lutPreset: FilmLUTPreset = .none
    var temperature: Double = 0.0   // -100 ... 100
    var tint: Double = 0.0          // -100 ... 100
    var exposure: Double = 0.0      // -3.0 ... 3.0 EV
    var contrast: Double = 0.0      // -100 ... 100
    var highlights: Double = 0.0    // -100 ... 100
    var shadows: Double = 0.0       // -100 ... 100
    var saturation: Double = 100.0  // 0 ... 200
    var vibrance: Double = 0.0      // -100 ... 100
    var sharpen: Double = 0.0       // 0 ... 100
    var blur: Double = 0.0          // 0 ... 40
    var vignette: Double = 0.0      // -5.0 ... 5.0

    var isDefault: Bool {
        lutPreset == .none &&
        temperature == 0 && tint == 0 &&
        exposure == 0 && contrast == 0 &&
        highlights == 0 && shadows == 0 &&
        saturation == 100 && vibrance == 0 &&
        sharpen == 0 && blur == 0 && vignette == 0
    }
}

struct GraphicStyle: Codable, Equatable {
    var text: String = "Premiere Title"
    var subtitle: String = ""
    var fontSize: Double = 64.0
    var textColorHex: UInt32 = 0xFFFFFF
    var backgroundColorHex: UInt32 = 0x000000
    var backgroundOpacity: Double = 0.55
    var verticalPosition: Double = 0.80  // 0.15 top ... 0.85 lower third
    var isBold: Bool = true
}

struct TimelineClip: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var mediaAssetID: UUID?      // nil for pure text/graphic clips
    var name: String
    var kind: MediaKind
    var trackID: UUID
    var startTime: Double        // Position on timeline in seconds
    var sourceStart: Double      // In-point in source media
    var duration: Double         // Timeline duration in seconds
    var speed: Double = 1.0      // Playback rate (0.25 ... 4.0)
    var volume: Double = 1.0     // Linear gain (0.0 ... 2.0)
    var isMuted: Bool = false
    var isEnabled: Bool = true
    var labelColor: ClipLabelColor = .iris
    var motion: MotionTransform = MotionTransform()
    var lumetri: LumetriGrade = LumetriGrade()
    var transitionIn: VideoTransitionType = .none
    var transitionInDuration: Double = 0.5
    var transitionOut: VideoTransitionType = .none
    var transitionOutDuration: Double = 0.5
    var graphic: GraphicStyle? = nil
    var linkedClipID: UUID? = nil

    var endTime: Double {
        startTime + duration
    }

    var sourceDurationUsed: Double {
        duration * speed
    }
}

enum TrackKind: String, Codable {
    case video
    case audio
}

struct TimelineTrack: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String             // V1, V2, V3, A1, A2, A3
    var kind: TrackKind
    var index: Int               // 1, 2, 3
    var isTargeted: Bool = false
    var isLocked: Bool = false
    var isSyncLocked: Bool = true
    var isVisible: Bool = true   // Video eye toggle
    var isMuted: Bool = false    // Audio M toggle
    var isSolo: Bool = false     // Audio S toggle
    var volumeDB: Double = 0.0   // -48 ... +6 dB
}

struct TimelineMarker: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var time: Double
    var name: String
    var comment: String = ""
    var colorHex: UInt32 = 0x34C759
}

struct SequenceModel: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String = "Sequence 01"
    var width: Double = 1920
    var height: Double = 1080
    var fps: Double = 30.0
    var tracks: [TimelineTrack]
    var clips: [TimelineClip]
    var markers: [TimelineMarker] = []

    var actualDuration: Double {
        clips.map { $0.endTime }.max() ?? 0.0
    }

    var duration: Double {
        max(actualDuration, 0.1)
    }

    var displayDuration: Double {
        max(actualDuration + 10.0, 20.0)
    }

    var videoTracksDescending: [TimelineTrack] {
        tracks.filter { $0.kind == .video }.sorted { $0.index > $1.index }
    }

    var audioTracksAscending: [TimelineTrack] {
        tracks.filter { $0.kind == .audio }.sorted { $0.index < $1.index }
    }

    static func makeDefault() -> SequenceModel {
        let tracks: [TimelineTrack] = [
            TimelineTrack(name: "V3", kind: .video, index: 3, isTargeted: false),
            TimelineTrack(name: "V2", kind: .video, index: 2, isTargeted: false),
            TimelineTrack(name: "V1", kind: .video, index: 1, isTargeted: true),
            TimelineTrack(name: "A1", kind: .audio, index: 1, isTargeted: true),
            TimelineTrack(name: "A2", kind: .audio, index: 2, isTargeted: false),
            TimelineTrack(name: "A3", kind: .audio, index: 3, isTargeted: false)
        ]
        return SequenceModel(name: "Sequence 01", tracks: tracks, clips: [], markers: [])
    }
}

struct FilmCraftProject: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String = "FilmCraft Premiere Project"
    var mediaAssets: [MediaAssetItem] = []
    var sequence: SequenceModel = SequenceModel.makeDefault()
    var updatedAt: Date = Date()
}

struct HistoryEntry: Identifiable, Equatable {
    let id = UUID()
    let actionName: String
    let timestamp: Date
    let snapshot: FilmCraftProject
}
