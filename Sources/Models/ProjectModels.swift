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
        if kind == .audio { return "صوت 48 kHz" }
        if kind == .graphic { return "عنوان جرافيك" }
        return "\(Int(width))×\(Int(height)) • \(Int(fps.rounded())) إطار"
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
    var text: String = "عنوان بريمير"
    var subtitle: String = ""
    var fontSize: Double = 64.0
    var textColorHex: UInt32 = 0xFFFFFF
    var backgroundColorHex: UInt32 = 0x000000
    var backgroundOpacity: Double = 0.55
    var verticalPosition: Double = 0.80  // 0.15 top ... 0.85 lower third
    var isBold: Bool = true
}

// MARK: - Adobe Premiere Pro Keyframe System

enum KeyframeProperty: String, CaseIterable, Codable, Identifiable {
    case positionX
    case positionY
    case scale
    case rotation
    case opacity
    case volume
    case exposure
    case blur

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .positionX: return "الموضع س"
        case .positionY: return "الموضع ص"
        case .scale: return "الحجم"
        case .rotation: return "الدوران"
        case .opacity: return "الشفافية"
        case .volume: return "مستوى الصوت"
        case .exposure: return "التعريض"
        case .blur: return "التمويه"
        }
    }
}

enum KeyframeInterpolation: String, CaseIterable, Codable, Identifiable {
    case linear = "Linear"
    case easeInOut = "Easy Ease"
    case easeIn = "Ease In"
    case easeOut = "Ease Out"
    case hold = "Hold"

    var id: String { rawValue }

    var arabicName: String {
        switch self {
        case .linear: return "خطي"
        case .easeInOut: return "ناعم"
        case .easeIn: return "دخول ناعم"
        case .easeOut: return "خروج ناعم"
        case .hold: return "ثابت"
        }
    }

    func ease(_ t: Double) -> Double {
        let x = max(0.0, min(1.0, t))
        switch self {
        case .linear:
            return x
        case .easeInOut:
            // Smooth cubic Hermite (Premiere Pro Easy Ease)
            return x * x * (3.0 - 2.0 * x)
        case .easeIn:
            return x * x
        case .easeOut:
            return 1.0 - (1.0 - x) * (1.0 - x)
        case .hold:
            return 0.0
        }
    }
}

struct KeyframePoint: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var localTime: Double   // Seconds relative to clip.startTime (0 ... clip.duration)
    var value: Double
    var interpolation: KeyframeInterpolation = .easeInOut
}

struct KeyframeTrack: Codable, Equatable {
    var isEnabled: Bool = false
    var keyframes: [KeyframePoint] = []

    var sortedKeyframes: [KeyframePoint] {
        keyframes.sorted { $0.localTime < $1.localTime }
    }

    func evaluate(at localTime: Double, fallback: Double) -> Double {
        guard isEnabled, !keyframes.isEmpty else { return fallback }
        let sorted = sortedKeyframes
        if sorted.count == 1 { return sorted[0].value }
        if localTime <= sorted[0].localTime { return sorted[0].value }
        if let last = sorted.last, localTime >= last.localTime { return last.value }

        for i in 0..<(sorted.count - 1) {
            let k0 = sorted[i]
            let k1 = sorted[i + 1]
            if localTime >= k0.localTime && localTime <= k1.localTime {
                let span = k1.localTime - k0.localTime
                if span <= 0.0001 { return k1.value }
                let rawT = (localTime - k0.localTime) / span
                let eased = k0.interpolation.ease(rawT)
                return k0.value + (k1.value - k0.value) * eased
            }
        }
        return fallback
    }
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
    var keyframeTracks: [String: KeyframeTrack] = [:]

    var endTime: Double {
        startTime + duration
    }

    var sourceDurationUsed: Double {
        duration * speed
    }

    var hasAnyKeyframes: Bool {
        keyframeTracks.values.contains { $0.isEnabled && !$0.keyframes.isEmpty }
    }

    func keyframeTrack(for property: KeyframeProperty) -> KeyframeTrack {
        keyframeTracks[property.rawValue] ?? KeyframeTrack()
    }

    func isKeyframeEnabled(for property: KeyframeProperty) -> Bool {
        keyframeTracks[property.rawValue]?.isEnabled ?? false
    }

    func baseValue(for property: KeyframeProperty) -> Double {
        switch property {
        case .positionX: return motion.positionX
        case .positionY: return motion.positionY
        case .scale: return motion.scale
        case .rotation: return motion.rotation
        case .opacity: return motion.opacity
        case .volume: return volume
        case .exposure: return lumetri.exposure
        case .blur: return lumetri.blur
        }
    }

    mutating func setBaseValue(_ value: Double, for property: KeyframeProperty) {
        switch property {
        case .positionX: motion.positionX = value
        case .positionY: motion.positionY = value
        case .scale: motion.scale = value
        case .rotation: motion.rotation = value
        case .opacity: motion.opacity = value
        case .volume: volume = value
        case .exposure: lumetri.exposure = value
        case .blur: lumetri.blur = value
        }
    }

    func evaluatedValue(for property: KeyframeProperty, at localTime: Double) -> Double {
        let base = baseValue(for: property)
        guard let track = keyframeTracks[property.rawValue] else { return base }
        return track.evaluate(at: localTime, fallback: base)
    }

    func keyframeAt(localTime: Double, for property: KeyframeProperty, tolerance: Double = 0.06) -> KeyframePoint? {
        guard let track = keyframeTracks[property.rawValue], track.isEnabled else { return nil }
        return track.keyframes.first { abs($0.localTime - localTime) <= tolerance }
    }

    func allKeyframeLocalTimes() -> [Double] {
        var times: [Double] = []
        for track in keyframeTracks.values where track.isEnabled {
            for kf in track.keyframes {
                if !times.contains(where: { abs($0 - kf.localTime) < 0.03 }) {
                    times.append(kf.localTime)
                }
            }
        }
        return times.sorted()
    }

    // Backward-compatible decoder so existing v1.0.x projects load seamlessly
    enum CodingKeys: String, CodingKey {
        case id, mediaAssetID, name, kind, trackID, startTime, sourceStart, duration
        case speed, volume, isMuted, isEnabled, labelColor, motion, lumetri
        case transitionIn, transitionInDuration, transitionOut, transitionOutDuration
        case graphic, linkedClipID, keyframeTracks
    }

    init(
        id: UUID = UUID(),
        mediaAssetID: UUID?,
        name: String,
        kind: MediaKind,
        trackID: UUID,
        startTime: Double,
        sourceStart: Double,
        duration: Double,
        speed: Double = 1.0,
        volume: Double = 1.0,
        isMuted: Bool = false,
        isEnabled: Bool = true,
        labelColor: ClipLabelColor = .iris,
        motion: MotionTransform = MotionTransform(),
        lumetri: LumetriGrade = LumetriGrade(),
        transitionIn: VideoTransitionType = .none,
        transitionInDuration: Double = 0.5,
        transitionOut: VideoTransitionType = .none,
        transitionOutDuration: Double = 0.5,
        graphic: GraphicStyle? = nil,
        linkedClipID: UUID? = nil,
        keyframeTracks: [String: KeyframeTrack] = [:]
    ) {
        self.id = id
        self.mediaAssetID = mediaAssetID
        self.name = name
        self.kind = kind
        self.trackID = trackID
        self.startTime = startTime
        self.sourceStart = sourceStart
        self.duration = duration
        self.speed = speed
        self.volume = volume
        self.isMuted = isMuted
        self.isEnabled = isEnabled
        self.labelColor = labelColor
        self.motion = motion
        self.lumetri = lumetri
        self.transitionIn = transitionIn
        self.transitionInDuration = transitionInDuration
        self.transitionOut = transitionOut
        self.transitionOutDuration = transitionOutDuration
        self.graphic = graphic
        self.linkedClipID = linkedClipID
        self.keyframeTracks = keyframeTracks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        mediaAssetID = try c.decodeIfPresent(UUID.self, forKey: .mediaAssetID)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(MediaKind.self, forKey: .kind)
        trackID = try c.decode(UUID.self, forKey: .trackID)
        startTime = try c.decode(Double.self, forKey: .startTime)
        sourceStart = try c.decode(Double.self, forKey: .sourceStart)
        duration = try c.decode(Double.self, forKey: .duration)
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? 1.0
        volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? 1.0
        isMuted = try c.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        labelColor = try c.decodeIfPresent(ClipLabelColor.self, forKey: .labelColor) ?? .iris
        motion = try c.decodeIfPresent(MotionTransform.self, forKey: .motion) ?? MotionTransform()
        lumetri = try c.decodeIfPresent(LumetriGrade.self, forKey: .lumetri) ?? LumetriGrade()
        transitionIn = try c.decodeIfPresent(VideoTransitionType.self, forKey: .transitionIn) ?? .none
        transitionInDuration = try c.decodeIfPresent(Double.self, forKey: .transitionInDuration) ?? 0.5
        transitionOut = try c.decodeIfPresent(VideoTransitionType.self, forKey: .transitionOut) ?? .none
        transitionOutDuration = try c.decodeIfPresent(Double.self, forKey: .transitionOutDuration) ?? 0.5
        graphic = try c.decodeIfPresent(GraphicStyle.self, forKey: .graphic)
        linkedClipID = try c.decodeIfPresent(UUID.self, forKey: .linkedClipID)
        keyframeTracks = try c.decodeIfPresent([String: KeyframeTrack].self, forKey: .keyframeTracks) ?? [:]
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
    var name: String = "التسلسل 01"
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
        return SequenceModel(name: "التسلسل 01", tracks: tracks, clips: [], markers: [])
    }
}

struct FilmCraftProject: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String = "مشروع فيلم كرافت بريمير"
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
