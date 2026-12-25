import AVFoundation
import UIKit

// MARK: - Options

enum AspectRatio: String, CaseIterable, Identifiable {
    case original, portrait, landscape, square

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return "Original"
        case .portrait: return "Portrait 9:16"
        case .landscape: return "Landscape 16:9"
        case .square: return "Square 1:1"
        }
    }

    func renderSize(natural: CGSize) -> CGSize {
        func even(_ v: CGFloat) -> CGFloat { max(2, (v / 2).rounded() * 2) }
        switch self {
        case .original:
            return CGSize(width: even(natural.width), height: even(natural.height))
        case .portrait:
            return CGSize(width: 1080, height: 1920)
        case .landscape:
            return CGSize(width: 1920, height: 1080)
        case .square:
            return CGSize(width: 1080, height: 1080)
        }
    }
}

enum OverlayCorner: String, CaseIterable, Identifiable {
    case topLeft, topRight, bottomLeft, bottomRight, top, bottom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        case .top: return "Top"
        case .bottom: return "Bottom"
        }
    }

    static let logoOptions: [OverlayCorner] = [.topLeft, .topRight, .bottomLeft, .bottomRight]
    static let textOptions: [OverlayCorner] = [.top, .bottom]
}

struct ExportOptions {
    var trimStart: TimeInterval = 0
    var trimEnd: TimeInterval = 0
    var aspect: AspectRatio = .original
    var logo: UIImage? = nil
    var logoCorner: OverlayCorner = .topRight
    var logoScale: CGFloat = 0.18
    var logoOpacity: CGFloat = 0.9
    var overlayText: String = ""
    var textCorner: OverlayCorner = .bottom
    var captions: [CaptionCue] = []
    var musicName: String? = nil
    var musicVolume: Float = 0.25
}

// MARK: - Captions

struct CaptionCue: Identifiable, Equatable {
    var id = UUID()
    var start: TimeInterval
    var end: TimeInterval
    var text: String
}

enum CaptionBuilder {
    /// Build caption cues from the script text, timed proportionally over the recording.
    static func cues(from script: String, duration: TimeInterval) -> [CaptionCue] {
        let words = script.split { $0.isWhitespace || $0.isNewline }.map(String.init)
        guard !words.isEmpty, duration > 0.5 else { return [] }

        var chunks: [String] = []
        var current: [String] = []
        for word in words {
            current.append(word)
            let joined = current.joined(separator: " ")
            if current.count >= 6 || joined.count >= 36 {
                chunks.append(joined)
                current = []
            }
        }
        if !current.isEmpty { chunks.append(current.joined(separator: " ")) }
        guard !chunks.isEmpty else { return [] }

        let totalChars = max(1, chunks.reduce(0) { $0 + $1.count })
        let usable = duration * 0.94
        var t = duration * 0.03
        var cues: [CaptionCue] = []
        for chunk in chunks {
            let d = usable * Double(chunk.count) / Double(totalChars)
            let end = min(duration, t + d)
            if end - t > 0.15 {
                cues.append(CaptionCue(start: t, end: end, text: chunk))
            }
            t = end
        }
        return cues
    }

    static func srt(from cues: [CaptionCue]) -> String {
        func timestamp(_ t: TimeInterval) -> String {
            let ms = max(0, Int((t * 1000).rounded()))
            let h = ms / 3_600_000
            let m = (ms % 3_600_000) / 60_000
            let s = (ms % 60_000) / 1000
            let r = ms % 1000
            return String(format: "%02d:%02d:%02d,%03d", h, m, s, r)
        }
        return cues.enumerated().map { index, cue in
            "\(index + 1)\n\(timestamp(cue.start)) --> \(timestamp(cue.end))\n\(cue.text)"
        }.joined(separator: "\n\n") + "\n"
    }
}

// MARK: - Exporter

enum VideoExporter {
    struct ExportError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func export(source: URL, options: ExportOptions, progress: @escaping (Double) -> Void) async throws -> URL {
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration).seconds
        guard duration > 0.05 else { throw ExportError(message: "The recording is empty.") }

        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let sourceVideo = videoTracks.first else { throw ExportError(message: "No video track found in this recording.") }
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)

        let naturalSize = try await sourceVideo.load(.naturalSize)
        let preferredTransform = try await sourceVideo.load(.preferredTransform)
        let nominalFrameRate = try await sourceVideo.load(.nominalFrameRate)

        let start = max(0, min(options.trimStart, duration - 0.1))
        let end = max(start + 0.1, min(options.trimEnd > 0 ? options.trimEnd : duration, duration))
        let exportDuration = end - start
        let timescale: CMTimeScale = 600
        let range = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: timescale), duration: CMTime(seconds: exportDuration, preferredTimescale: timescale))

        // --- Composition -------------------------------------------------------
        let composition = AVMutableComposition()
        guard let compVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ExportError(message: "Could not create a video track.")
        }
        try compVideo.insertTimeRange(range, of: sourceVideo, at: .zero)
        compVideo.preferredTransform = preferredTransform

        var compAudio: AVMutableCompositionTrack? = nil
        if let sourceAudio = audioTracks.first,
           let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? track.insertTimeRange(range, of: sourceAudio, at: .zero)
            compAudio = track
        }

        var compMusic: AVMutableCompositionTrack? = nil
        if let musicName = options.musicName, let musicURL = Bundle.main.url(forResource: musicName, withExtension: "wav") {
            let musicAsset = AVURLAsset(url: musicURL)
            if let mTrack = try? await musicAsset.loadTracks(withMediaType: .audio).first,
               let mDuration = try? await musicAsset.load(.duration),
               mDuration.seconds > 0.1,
               let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                let total = CMTime(seconds: exportDuration, preferredTimescale: timescale)
                var position = CMTime.zero
                var guardCount = 0
                while position < total && guardCount < 60 {
                    guardCount += 1
                    let remaining = total - position
                    let chunk = min(mDuration, remaining)
                    try? target.insertTimeRange(CMTimeRange(start: .zero, duration: chunk), of: mTrack, at: position)
                    position = position + chunk
                }
                compMusic = target
            }
        }

        // --- Video composition (orientation, crop to aspect ratio, size) ------
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let oriented = CGSize(width: abs(transformedRect.width), height: abs(transformedRect.height))
        let renderSize = options.aspect.renderSize(natural: oriented)
        let fps = nominalFrameRate > 0 ? min(max(nominalFrameRate, 24), 60) : 30

        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: Int32(fps.rounded()))

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: exportDuration, preferredTimescale: timescale))
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideo)

        let scale = max(renderSize.width / max(1, oriented.width), renderSize.height / max(1, oriented.height))
        var transform = preferredTransform
        transform = transform.concatenating(CGAffineTransform(translationX: -transformedRect.minX, y: -transformedRect.minY))
        transform = transform.concatenating(CGAffineTransform(scaleX: scale, y: scale))
        transform = transform.concatenating(CGAffineTransform(
            translationX: (renderSize.width - oriented.width * scale) / 2,
            y: (renderSize.height - oriented.height * scale) / 2
        ))
        layerInstruction.setTransform(transform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]

        // --- Overlay layers ---------------------------------------------------
        let parentLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: renderSize)
        let videoLayer = CALayer()
        videoLayer.frame = parentLayer.frame
        parentLayer.addSublayer(videoLayer)

        if let logo = options.logo, let cg = logo.cgImage ?? logo.cgImageForOverlay() {
            let logoLayer = CALayer()
            logoLayer.contents = cg
            logoLayer.contentsGravity = .resizeAspect
            logoLayer.opacity = Float(max(0, min(1, options.logoOpacity)))
            let w = renderSize.width * max(0.05, min(0.5, options.logoScale))
            let ratio = CGFloat(cg.height) / CGFloat(max(1, cg.width))
            let h = w * ratio
            let m = renderSize.width * 0.04
            let x: CGFloat
            let y: CGFloat
            switch options.logoCorner {
            case .topLeft: x = m; y = m
            case .bottomLeft: x = m; y = renderSize.height - h - m
            case .bottomRight: x = renderSize.width - w - m; y = renderSize.height - h - m
            default: x = renderSize.width - w - m; y = m
            }
            logoLayer.frame = CGRect(x: x, y: y, width: w, height: h)
            parentLayer.addSublayer(logoLayer)
        }

        if !options.overlayText.isEmpty {
            let size = renderSize
            let fontSize = size.width * 0.055
            let (container, contentSize) = makeTextBox(text: options.overlayText, fontSize: fontSize, maxWidth: size.width * 0.86, textColor: .white, background: nil)
            let m = size.width * 0.05
            let x = (size.width - contentSize.width) / 2
            let y: CGFloat = options.textCorner == .top ? m : size.height - contentSize.height - m
            container.frame = CGRect(x: x, y: y, width: contentSize.width, height: contentSize.height)
            parentLayer.addSublayer(container)
        }

        for (index, cue) in options.captions.enumerated() {
            let cueStart = max(cue.start, start)
            let cueEnd = min(cue.end, end)
            guard cueEnd - cueStart > 0.15 else { continue }
            let fontSize = renderSize.width * 0.042
            let (container, contentSize) = makeTextBox(
                text: cue.text,
                fontSize: fontSize,
                maxWidth: renderSize.width * 0.84,
                textColor: .white,
                background: UIColor(white: 0, alpha: 0.62)
            )
            let x = (renderSize.width - contentSize.width) / 2
            let y = renderSize.height - contentSize.height - renderSize.height * 0.075
            container.frame = CGRect(x: x, y: y, width: contentSize.width, height: contentSize.height)
            container.opacity = 0

            let anim = CAKeyframeAnimation(keyPath: "opacity")
            anim.values = [0, 1, 1, 0]
            anim.keyTimes = [0, 0.02, 0.98, 1]
            anim.beginTime = AVCoreAnimationBeginTimeAtZero + (cueStart - start)
            anim.duration = cueEnd - cueStart
            anim.fillMode = .both
            anim.isRemovedOnCompletion = false
            container.add(anim, forKey: "caption-\(index)")
            parentLayer.addSublayer(container)
        }

        videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer: videoLayer, in: parentLayer)

        // --- Audio mix --------------------------------------------------------
        var audioMix: AVMutableAudioMix? = nil
        if compMusic != nil || compAudio != nil {
            let mix = AVMutableAudioMix()
            var parameters: [AVMutableAudioMixInputParameters] = []
            if let a = compAudio {
                let p = AVMutableAudioMixInputParameters(track: a)
                p.setVolume(1.0, at: .zero)
                parameters.append(p)
            }
            if let m = compMusic {
                let p = AVMutableAudioMixInputParameters(track: m)
                p.setVolume(options.musicVolume, at: .zero)
                parameters.append(p)
            }
            mix.inputParameters = parameters
            audioMix = mix
        }

        // --- Export -----------------------------------------------------------
        let outURL = AppPaths.exports.appendingPathComponent("edited-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(4)).mp4")
        try? FileManager.default.removeItem(at: outURL)
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw ExportError(message: "Could not create an export session.")
        }
        session.outputURL = outURL
        session.outputFileType = .mp4
        session.videoComposition = videoComposition
        session.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: exportDuration, preferredTimescale: timescale))
        session.audioMix = audioMix
        session.shouldOptimizeForNetworkUse = true

        let progressTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in
            progress(Double(session.progress))
        }
        defer { progressTimer.invalidate() }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            session.exportAsynchronously {
                if session.status == .completed {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: session.error ?? ExportError(message: "Export failed."))
                }
            }
        }
        progress(1.0)
        return outURL
    }

    /// Draws text into a rounded text box layer. Returns the layer (origin at 0,0) and its size.
    private static func makeTextBox(text: String, fontSize: CGFloat, maxWidth: CGFloat, textColor: UIColor, background: UIColor?) -> (CALayer, CGSize) {
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        let attr = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: style
        ])
        let bounds = attr.boundingRect(
            with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let textW = ceil(min(maxWidth, bounds.width)) + 2
        let textH = ceil(bounds.height) + 4

        let container = CALayer()
        let hasBackground = background != nil
        let padX: CGFloat = hasBackground ? fontSize * 0.6 : 4
        let padY: CGFloat = hasBackground ? fontSize * 0.28 : 4
        let size = CGSize(width: textW + padX * 2, height: textH + padY * 2)
        container.frame = CGRect(origin: .zero, size: size)
        if let bg = background {
            container.backgroundColor = bg.cgColor
            container.cornerRadius = fontSize * 0.32
        }

        let textLayer = CATextLayer()
        textLayer.string = attr
        textLayer.isWrapped = true
        textLayer.alignmentMode = .center
        textLayer.contentsScale = 3.0
        textLayer.frame = CGRect(x: padX, y: padY, width: textW, height: textH)
        container.addSublayer(textLayer)
        return (container, size)
    }
}

private extension UIImage {
    /// Fallback for CIImage-backed images.
    func cgImageForOverlay() -> CGImage? {
        if let cg = ciImage.map({ CIContext().createCGImage($0, from: $0.extent) }) {
            return cg
        }
        return nil
    }
}
