import Foundation
import AVFoundation
import CoreImage
import Metal
import UIKit

struct PremiereLayerSpec {
    let trackID: CMPersistentTrackID
    let preferredTransform: CGAffineTransform
    let clipStartTime: Double
    let clipDuration: Double
    let motion: MotionTransform
    let lumetri: LumetriGrade
    let transitionIn: VideoTransitionType
    let transitionInDuration: Double
    let transitionOut: VideoTransitionType
    let transitionOutDuration: Double
    let imageURL: URL?
    let keyframeTracks: [String: KeyframeTrack]

    func evaluatedMotion(at localTime: Double) -> MotionTransform {
        guard !keyframeTracks.isEmpty else { return motion }
        var m = motion
        if let t = keyframeTracks[KeyframeProperty.positionX.rawValue] {
            m.positionX = t.evaluate(at: localTime, fallback: m.positionX)
        }
        if let t = keyframeTracks[KeyframeProperty.positionY.rawValue] {
            m.positionY = t.evaluate(at: localTime, fallback: m.positionY)
        }
        if let t = keyframeTracks[KeyframeProperty.scale.rawValue] {
            m.scale = t.evaluate(at: localTime, fallback: m.scale)
        }
        if let t = keyframeTracks[KeyframeProperty.rotation.rawValue] {
            m.rotation = t.evaluate(at: localTime, fallback: m.rotation)
        }
        if let t = keyframeTracks[KeyframeProperty.opacity.rawValue] {
            m.opacity = t.evaluate(at: localTime, fallback: m.opacity)
        }
        return m
    }

    func evaluatedLumetri(at localTime: Double) -> LumetriGrade {
        guard !keyframeTracks.isEmpty else { return lumetri }
        var g = lumetri
        if let t = keyframeTracks[KeyframeProperty.exposure.rawValue] {
            g.exposure = t.evaluate(at: localTime, fallback: g.exposure)
        }
        if let t = keyframeTracks[KeyframeProperty.blur.rawValue] {
            g.blur = t.evaluate(at: localTime, fallback: g.blur)
        }
        return g
    }
}

struct PremiereGraphicOverlaySpec {
    let clipStartTime: Double
    let clipDuration: Double
    let motion: MotionTransform
    let graphic: GraphicStyle
    let transitionIn: VideoTransitionType
    let transitionInDuration: Double
    let transitionOut: VideoTransitionType
    let transitionOutDuration: Double
    let keyframeTracks: [String: KeyframeTrack]

    func evaluatedMotion(at localTime: Double) -> MotionTransform {
        guard !keyframeTracks.isEmpty else { return motion }
        var m = motion
        if let t = keyframeTracks[KeyframeProperty.positionX.rawValue] {
            m.positionX = t.evaluate(at: localTime, fallback: m.positionX)
        }
        if let t = keyframeTracks[KeyframeProperty.positionY.rawValue] {
            m.positionY = t.evaluate(at: localTime, fallback: m.positionY)
        }
        if let t = keyframeTracks[KeyframeProperty.scale.rawValue] {
            m.scale = t.evaluate(at: localTime, fallback: m.scale)
        }
        if let t = keyframeTracks[KeyframeProperty.rotation.rawValue] {
            m.rotation = t.evaluate(at: localTime, fallback: m.rotation)
        }
        if let t = keyframeTracks[KeyframeProperty.opacity.rawValue] {
            m.opacity = t.evaluate(at: localTime, fallback: m.opacity)
        }
        return m
    }
}

final class PremiereCompositionInstruction: NSObject, AVVideoCompositionInstructionProtocol {
    var timeRange: CMTimeRange
    var enablePostProcessing: Bool = false
    var containsTweening: Bool = true
    var requiredSourceTrackIDs: [NSValue]?
    var passthroughTrackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid

    let layers: [PremiereLayerSpec]           // Ordered bottom-to-top (V1 -> V2 -> V3)
    let graphics: [PremiereGraphicOverlaySpec]
    let renderSize: CGSize

    init(
        timeRange: CMTimeRange,
        layers: [PremiereLayerSpec],
        graphics: [PremiereGraphicOverlaySpec],
        renderSize: CGSize
    ) {
        self.timeRange = timeRange
        self.layers = layers
        self.graphics = graphics
        self.renderSize = renderSize
        let trackIDs = layers
            .filter { $0.trackID != kCMPersistentTrackID_Invalid }
            .map { NSNumber(value: $0.trackID) }
        self.requiredSourceTrackIDs = trackIDs.isEmpty ? nil : trackIDs
        super.init()
    }
}

/// Custom real-time CoreImage + Metal AVVideoCompositing engine for FilmCraft Pro.
/// Handles multi-track V1/V2/V3 layering, iPhone preferredTransform orientation,
/// Keyframe-animated Motion (Position/Scale/Rotation/Opacity), Lumetri Color grading & LUTs,
/// Transitions (Cross Dissolve, Dip to Black/White), and Essential Graphics titles.
final class PremiereVideoCompositor: NSObject, AVVideoCompositing {
    private let renderQueue = DispatchQueue(label: "com.filmcraft.compositor.render", qos: .userInteractive)
    private let colorSpace: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private let ciContext: CIContext = {
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        if let device = MTLCreateSystemDefaultDevice() {
            return CIContext(mtlDevice: device, options: [.workingColorSpace: cs, .outputColorSpace: cs])
        }
        return CIContext(options: [.workingColorSpace: cs, .outputColorSpace: cs])
    }()
    private var stillImageCache: [URL: CIImage] = [:]

    var sourcePixelBufferAttributes: [String: Any]? {
        [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferMetalCompatibilityKey as String: true
        ]
    }

    var requiredPixelBufferAttributesForRenderContext: [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferMetalCompatibilityKey as String: true
        ]
    }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ asyncVideoCompositionRequest: AVAsynchronousVideoCompositionRequest) {
        renderQueue.async {
            self.processRequest(asyncVideoCompositionRequest)
        }
    }

    func cancelAllPendingVideoCompositionRequests() {}

    private func processRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let instruction = request.videoCompositionInstruction as? PremiereCompositionInstruction else {
            request.finish(with: NSError(domain: "PremiereVideoCompositor", code: -1, userInfo: nil))
            return
        }

        guard let outputBuffer = request.renderContext.newPixelBuffer() else {
            request.finish(with: NSError(domain: "PremiereVideoCompositor", code: -2, userInfo: nil))
            return
        }

        let renderSize = instruction.renderSize
        let canvasRect = CGRect(origin: .zero, size: renderSize)
        let currentSeconds = CMTimeGetSeconds(request.compositionTime)

        // Start with pure black canvas
        var compositeImage = CIImage(color: CIColor.black).cropped(to: canvasRect)

        // Composite video & image layers bottom-to-top
        for layer in instruction.layers {
            guard var layerImage = extractImage(for: layer, request: request) else { continue }
            let localTime = max(0, currentSeconds - layer.clipStartTime)
            let animMotion = layer.evaluatedMotion(at: localTime)
            let animLumetri = layer.evaluatedLumetri(at: localTime)

            // 1. Apply Keyframe-Animated Lumetri Color & Video Effects
            layerImage = applyLumetri(animLumetri, to: layerImage)

            // 2. Fit source into sequence renderSize + apply Keyframe-Animated Motion transform
            layerImage = fitAndTransform(layerImage, motion: animMotion, into: renderSize)

            // 3. Apply Transition In/Out & Keyframe-Animated Opacity
            let (alpha, dipColor) = transitionEnvelope(
                currentTime: currentSeconds,
                startTime: layer.clipStartTime,
                duration: layer.clipDuration,
                tIn: layer.transitionIn,
                tInDur: layer.transitionInDuration,
                tOut: layer.transitionOut,
                tOutDur: layer.transitionOutDuration
            )

            let finalOpacity = max(0.0, min(1.0, (animMotion.opacity / 100.0) * alpha))
            if finalOpacity < 0.999 {
                layerImage = applyAlpha(finalOpacity, to: layerImage)
            }

            if let dipColor = dipColor, alpha < 0.999 {
                let dipSolid = CIImage(color: dipColor).cropped(to: canvasRect)
                compositeImage = dipSolid.composited(over: compositeImage)
            }

            compositeImage = layerImage.composited(over: compositeImage).cropped(to: canvasRect)
        }

        // Composite Keyframe-Animated Essential Graphics / Text Titles on top
        for graphicSpec in instruction.graphics {
            let localTime = max(0, currentSeconds - graphicSpec.clipStartTime)
            let animMotion = graphicSpec.evaluatedMotion(at: localTime)
            if var graphicCI = renderGraphicOverlay(graphicSpec, motion: animMotion, renderSize: renderSize) {
                if abs(animMotion.rotation) > 0.01 {
                    let rad = CGFloat(-animMotion.rotation * .pi / 180.0)
                    let cx = renderSize.width * 0.5
                    let cy = renderSize.height * 0.5
                    let rot = CGAffineTransform(translationX: -cx, y: -cy)
                        .concatenating(CGAffineTransform(rotationAngle: rad))
                        .concatenating(CGAffineTransform(translationX: cx, y: cy))
                    graphicCI = graphicCI.transformed(by: rot)
                }
                let (alpha, _) = transitionEnvelope(
                    currentTime: currentSeconds,
                    startTime: graphicSpec.clipStartTime,
                    duration: graphicSpec.clipDuration,
                    tIn: graphicSpec.transitionIn,
                    tInDur: graphicSpec.transitionInDuration,
                    tOut: graphicSpec.transitionOut,
                    tOutDur: graphicSpec.transitionOutDuration
                )
                let opacity = max(0.0, min(1.0, (animMotion.opacity / 100.0) * alpha))
                if opacity < 0.999 {
                    graphicCI = applyAlpha(opacity, to: graphicCI)
                }
                compositeImage = graphicCI.composited(over: compositeImage).cropped(to: canvasRect)
            }
        }

        ciContext.render(compositeImage, to: outputBuffer, bounds: canvasRect, colorSpace: colorSpace)
        request.finish(withComposedVideoFrame: outputBuffer)
    }

    private func extractImage(for layer: PremiereLayerSpec, request: AVAsynchronousVideoCompositionRequest) -> CIImage? {
        if let imageURL = layer.imageURL {
            if let cached = stillImageCache[imageURL] {
                return cached
            }
            if let uiImg = UIImage(contentsOfFile: imageURL.path), let ci = CIImage(image: uiImg) {
                let normalized: CIImage
                if ci.extent.origin != .zero {
                    normalized = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.origin.x, y: -ci.extent.origin.y))
                } else {
                    normalized = ci
                }
                stillImageCache[imageURL] = normalized
                return normalized
            }
            return nil
        }
        guard layer.trackID != kCMPersistentTrackID_Invalid,
              let pb = request.sourceFrame(byTrackID: layer.trackID) else {
            return nil
        }

        var image = CIImage(cvPixelBuffer: pb)

        // Apply AVAssetTrack preferredTransform for iPhone portrait/rotated/mirrored videos.
        let t = layer.preferredTransform
        if !t.isIdentity {
            let angle = atan2(t.b, t.a)
            let det = t.a * t.d - t.b * t.c
            if det < 0 {
                image = image.transformed(by: CGAffineTransform(scaleX: -1, y: 1))
            }
            if abs(angle) > 0.01 {
                image = image.transformed(by: CGAffineTransform(rotationAngle: -angle))
            }
        }
        // Normalize origin back to (0, 0)
        let ext = image.extent
        if ext.origin.x != 0 || ext.origin.y != 0 {
            image = image.transformed(by: CGAffineTransform(translationX: -ext.origin.x, y: -ext.origin.y))
        }
        return image
    }

    private func fitAndTransform(_ image: CIImage, motion: MotionTransform, into renderSize: CGSize) -> CIImage {
        let ext = image.extent
        guard ext.width > 0 && ext.height > 0 else { return image }

        // Aspect-fit base scale
        let fitScale = min(renderSize.width / ext.width, renderSize.height / ext.height)
        let userScale = fitScale * CGFloat(max(0.05, motion.scale / 100.0))

        // Center image around origin (0,0)
        var transform = CGAffineTransform(translationX: -ext.midX, y: -ext.midY)
        transform = transform.concatenating(CGAffineTransform(scaleX: userScale, y: userScale))

        if abs(motion.rotation) > 0.01 {
            let rad = CGFloat(-motion.rotation * .pi / 180.0)
            transform = transform.concatenating(CGAffineTransform(rotationAngle: rad))
        }

        let offsetX = CGFloat(motion.positionX) * renderSize.width * 0.5
        let offsetY = CGFloat(-motion.positionY) * renderSize.height * 0.5
        transform = transform.concatenating(
            CGAffineTransform(
                translationX: renderSize.width * 0.5 + offsetX,
                y: renderSize.height * 0.5 + offsetY
            )
        )

        return image.transformed(by: transform)
    }

    private func applyLumetri(_ grade: LumetriGrade, to input: CIImage) -> CIImage {
        guard !grade.isDefault else { return input }
        var image = input

        // 1. LUT Preset Look
        switch grade.lutPreset {
        case .none:
            break
        case .cinematicTealOrange:
            if let f = CIFilter(name: "CITemperatureAndTint") {
                f.setValue(image, forKey: kCIInputImageKey)
                f.setValue(CIVector(x: 6900, y: 8), forKey: "inputNeutral")
                f.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
                if let out = f.outputImage { image = out }
            }
            if let f = CIFilter(name: "CIColorControls") {
                f.setValue(image, forKey: kCIInputImageKey)
                f.setValue(1.16, forKey: kCIInputContrastKey)
                f.setValue(1.15, forKey: kCIInputSaturationKey)
                if let out = f.outputImage { image = out }
            }
        case .kodakFilm:
            if let f = CIFilter(name: "CIPhotoEffectTransfer") {
                f.setValue(image, forKey: kCIInputImageKey)
                if let out = f.outputImage { image = out }
            }
        case .monochromeNoir:
            if let f = CIFilter(name: "CIPhotoEffectNoir") {
                f.setValue(image, forKey: kCIInputImageKey)
                if let out = f.outputImage { image = out }
            }
        case .vintageChrome:
            if let f = CIFilter(name: "CIPhotoEffectChrome") {
                f.setValue(image, forKey: kCIInputImageKey)
                if let out = f.outputImage { image = out }
            }
        case .bleachBypass:
            if let f = CIFilter(name: "CIPhotoEffectProcess") {
                f.setValue(image, forKey: kCIInputImageKey)
                if let out = f.outputImage { image = out }
            }
        case .coolCyber:
            if let f = CIFilter(name: "CITemperatureAndTint") {
                f.setValue(image, forKey: kCIInputImageKey)
                f.setValue(CIVector(x: 5200, y: -12), forKey: "inputNeutral")
                f.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
                if let out = f.outputImage { image = out }
            }
        }

        // 2. White Balance (Temperature & Tint)
        if abs(grade.temperature) > 0.1 || abs(grade.tint) > 0.1 {
            if let f = CIFilter(name: "CITemperatureAndTint") {
                f.setValue(image, forKey: kCIInputImageKey)
                let neutralTemp = 6500.0 + grade.temperature * 22.0
                let neutralTint = grade.tint * 0.8
                f.setValue(CIVector(x: neutralTemp, y: neutralTint), forKey: "inputNeutral")
                f.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
                if let out = f.outputImage { image = out }
            }
        }

        // 3. Exposure
        if abs(grade.exposure) > 0.01 {
            if let f = CIFilter(name: "CIExposureAdjust") {
                f.setValue(image, forKey: kCIInputImageKey)
                f.setValue(grade.exposure, forKey: kCIInputEVKey)
                if let out = f.outputImage { image = out }
            }
        }

        // 4. Contrast & Saturation
        if abs(grade.contrast) > 0.1 || abs(grade.saturation - 100.0) > 0.1 {
            if let f = CIFilter(name: "CIColorControls") {
                f.setValue(image, forKey: kCIInputImageKey)
                let contrastVal = max(0.25, 1.0 + grade.contrast / 100.0 * 0.65)
                let satVal = max(0.0, grade.saturation / 100.0)
                f.setValue(contrastVal, forKey: kCIInputContrastKey)
                f.setValue(satVal, forKey: kCIInputSaturationKey)
                if let out = f.outputImage { image = out }
            }
        }

        // 5. Highlights & Shadows
        if abs(grade.highlights) > 0.1 || abs(grade.shadows) > 0.1 {
            if let f = CIFilter(name: "CIHighlightShadowAdjust") {
                f.setValue(image, forKey: kCIInputImageKey)
                f.setValue(1.0 + (grade.highlights / 100.0) * 0.5, forKey: "inputHighlightAmount")
                f.setValue((grade.shadows / 100.0) * 0.6, forKey: "inputShadowAmount")
                if let out = f.outputImage { image = out }
            }
        }

        // 6. Vibrance
        if abs(grade.vibrance) > 0.1 {
            if let f = CIFilter(name: "CIVibrance") {
                f.setValue(image, forKey: kCIInputImageKey)
                f.setValue(grade.vibrance / 100.0, forKey: "inputAmount")
                if let out = f.outputImage { image = out }
            }
        }

        // 7. Sharpen
        if grade.sharpen > 0.5 {
            if let f = CIFilter(name: "CISharpenLuminance") {
                f.setValue(image, forKey: kCIInputImageKey)
                f.setValue((grade.sharpen / 100.0) * 1.4, forKey: kCIInputSharpnessKey)
                if let out = f.outputImage { image = out }
            }
        }

        // 8. Gaussian Blur
        if grade.blur > 0.2 {
            let origExtent = image.extent
            if let f = CIFilter(name: "CIGaussianBlur") {
                f.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
                f.setValue(grade.blur, forKey: kCIInputRadiusKey)
                if let out = f.outputImage { image = out.cropped(to: origExtent) }
            }
        }

        // 9. Vignette
        if abs(grade.vignette) > 0.05 {
            if let f = CIFilter(name: "CIVignette") {
                f.setValue(image, forKey: kCIInputImageKey)
                f.setValue(grade.vignette * 0.5, forKey: kCIInputIntensityKey)
                f.setValue(1.8, forKey: kCIInputRadiusKey)
                if let out = f.outputImage { image = out }
            }
        }

        return image
    }

    private func applyAlpha(_ alpha: Double, to image: CIImage) -> CIImage {
        guard let f = CIFilter(name: "CIColorMatrix") else { return image }
        f.setValue(image, forKey: kCIInputImageKey)
        f.setValue(CIVector(x: 0, y: 0, z: 0, w: CGFloat(alpha)), forKey: "inputAVector")
        return f.outputImage ?? image
    }

    private func transitionEnvelope(
        currentTime: Double,
        startTime: Double,
        duration: Double,
        tIn: VideoTransitionType,
        tInDur: Double,
        tOut: VideoTransitionType,
        tOutDur: Double
    ) -> (Double, CIColor?) {
        var alpha = 1.0
        var dip: CIColor? = nil
        let localTime = currentTime - startTime

        if tIn != .none && tInDur > 0.01 && localTime >= 0 && localTime < tInDur {
            let p = max(0, min(1, localTime / tInDur))
            alpha = min(alpha, p)
            if tIn == .dipToBlack { dip = CIColor.black }
            if tIn == .dipToWhite { dip = CIColor.white }
        }

        let remaining = duration - localTime
        if tOut != .none && tOutDur > 0.01 && remaining >= 0 && remaining < tOutDur {
            let p = max(0, min(1, remaining / tOutDur))
            alpha = min(alpha, p)
            if tOut == .dipToBlack { dip = CIColor.black }
            if tOut == .dipToWhite { dip = CIColor.white }
        }

        return (alpha, dip)
    }

    private func renderGraphicOverlay(_ spec: PremiereGraphicOverlaySpec, motion: MotionTransform, renderSize: CGSize) -> CIImage? {
        let style = spec.graphic
        let renderer = UIGraphicsImageRenderer(size: renderSize)
        let uiImage = renderer.image { _ in
            let w = renderSize.width
            let h = renderSize.height
            let scaleFactor = w / 1920.0
            let fontSize = CGFloat(style.fontSize) * scaleFactor * CGFloat(motion.scale / 100.0)
            let weight: UIFont.Weight = style.isBold ? .bold : .regular
            let mainFont = UIFont.systemFont(ofSize: max(16, fontSize), weight: weight)
            let subFont = UIFont.systemFont(ofSize: max(12, fontSize * 0.55), weight: .medium)

            let textColor = uiColor(hex: style.textColorHex, alpha: 1.0)
            let bgColor = uiColor(hex: style.backgroundColorHex, alpha: style.backgroundOpacity)

            let mainAttrs: [NSAttributedString.Key: Any] = [
                .font: mainFont,
                .foregroundColor: textColor
            ]
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: subFont,
                .foregroundColor: textColor.withAlphaComponent(0.88)
            ]

            let mainStr = style.text as NSString
            let subStr = style.subtitle as NSString
            let mainSize = mainStr.size(withAttributes: mainAttrs)
            let subSize = style.subtitle.isEmpty ? .zero : subStr.size(withAttributes: subAttrs)

            let padX: CGFloat = 34 * scaleFactor
            let padY: CGFloat = 18 * scaleFactor
            let boxW = max(mainSize.width, subSize.width) + padX * 2
            let boxH = mainSize.height + (style.subtitle.isEmpty ? 0 : subSize.height + 8 * scaleFactor) + padY * 2

            let centerX = w * 0.5 + CGFloat(motion.positionX) * w * 0.5
            let centerY = h * CGFloat(style.verticalPosition) + CGFloat(motion.positionY) * h * 0.5
            let boxRect = CGRect(x: centerX - boxW / 2, y: centerY - boxH / 2, width: boxW, height: boxH)

            if style.backgroundOpacity > 0.01 {
                bgColor.setFill()
                UIBezierPath(roundedRect: boxRect, cornerRadius: 10 * scaleFactor).fill()

                // Premiere Accent Bar on left of lower third
                UIColor(red: 0.18, green: 0.55, blue: 0.92, alpha: 1.0).setFill()
                UIBezierPath(
                    roundedRect: CGRect(x: boxRect.minX, y: boxRect.minY, width: 8 * scaleFactor, height: boxRect.height),
                    cornerRadius: 4 * scaleFactor
                ).fill()
            }

            mainStr.draw(
                at: CGPoint(x: centerX - mainSize.width / 2, y: boxRect.minY + padY),
                withAttributes: mainAttrs
            )

            if !style.subtitle.isEmpty {
                subStr.draw(
                    at: CGPoint(x: centerX - subSize.width / 2, y: boxRect.minY + padY + mainSize.height + 8 * scaleFactor),
                    withAttributes: subAttrs
                )
            }
        }

        return CIImage(image: uiImage)
    }

    private func uiColor(hex: UInt32, alpha: Double) -> UIColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: CGFloat(alpha))
    }
}
