import SwiftUI
import AVFoundation
import AVKit
import UIKit

// MARK: - Picture in Picture prompter

final class PiPPrompter: NSObject, ObservableObject, AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {
    private let displayLayer = AVSampleBufferDisplayLayer()
    private var pipController: AVPictureInPictureController?
    private var renderTimer: Timer?
    private var lines: [String] = []
    private var offset: CGFloat = 0
    private var frameIndex: Int64 = 0
    private let renderSize = CGSize(width: 640, height: 360)
    private let fontSize: CGFloat = 30
    private let lineHeight: CGFloat = 40
    private let scrollSpeed: CGFloat = 34

    @Published var isActive = false
    @Published var isPlaying = true
    @Published var supported = AVPictureInPictureController.isPictureInPictureSupported()

    func start(text: String) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }

        lines = wrap(text: clean)
        offset = 0
        frameIndex = 0
        isPlaying = true
        configureAudioSession()

        displayLayer.videoGravity = .resizeAspect
        displayLayer.frame = CGRect(origin: .zero, size: renderSize)

        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer, playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        pipController = controller

        renderFrame()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self = self, let controller = self.pipController else { return }
            if controller.isPictureInPicturePossible {
                controller.startPictureInPicture()
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    if let controller = self.pipController, controller.isPictureInPicturePossible {
                        controller.startPictureInPicture()
                    }
                }
            }
        }

        renderTimer?.invalidate()
        renderTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func stop() {
        renderTimer?.invalidate()
        renderTimer = nil
        if let controller = pipController, controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
        }
        pipController = nil
        isActive = false
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)
    }

    private func tick() {
        if isPlaying && !lines.isEmpty {
            offset += scrollSpeed / 15.0
            let total = CGFloat(lines.count) * lineHeight
            if offset > total + renderSize.height * 0.3 { offset = 0 }
        }
        renderFrame()
    }

    // MARK: Rendering

    private func wrap(text: String) -> [String] {
        let font = UIFont.systemFont(ofSize: fontSize, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let maxWidth = renderSize.width - 48
        var out: [String] = []
        for paragraph in text.components(separatedBy: .newlines) {
            let trimmed = paragraph.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                out.append("")
                continue
            }
            var current = ""
            for word in trimmed.split(separator: " ") {
                let candidate = current.isEmpty ? String(word) : current + " " + word
                let width = (candidate as NSString).size(withAttributes: attrs).width
                if width > maxWidth && !current.isEmpty {
                    out.append(current)
                    current = String(word)
                } else {
                    current = candidate
                }
            }
            if !current.isEmpty { out.append(current) }
        }
        return out
    }

    private func renderFrame() {
        let width = Int(renderSize.width)
        let height = Int(renderSize.height)
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA
        ]
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pixelBuffer)
        guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let ctx = CGContext(
            data: base,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo.rawValue
        ) else { return }

        // Flip to a top-left origin so UIKit text drawing lands upright.
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)

        ctx.setFillColor(UIColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))

        let font = UIFont.systemFont(ofSize: fontSize, weight: .bold)
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        let readingY = renderSize.height * 0.30

        UIGraphicsPushContext(ctx)
        if lines.isEmpty {
            let attr = NSAttributedString(string: "No script text", attributes: [.font: font, .foregroundColor: UIColor.white.withAlphaComponent(0.6), .paragraphStyle: style])
            attr.draw(in: CGRect(x: 24, y: renderSize.height / 2 - 20, width: renderSize.width - 48, height: 40))
        } else {
            let activeLine = Int(max(0, readingY + offset) / lineHeight)
            for (index, line) in lines.enumerated() {
                let y = readingY - offset + CGFloat(index) * lineHeight
                if y < -lineHeight || y > renderSize.height { continue }
                let color: UIColor = index == activeLine ? UIColor(red: 0.48, green: 0.96, blue: 0.28, alpha: 1) : .white
                let attr = NSAttributedString(string: line, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
                attr.draw(in: CGRect(x: 24, y: y, width: renderSize.width - 48, height: lineHeight))
            }
        }
        UIGraphicsPopContext()

        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescriptionOut: &format)
        guard let formatDescription = format else { return }
        frameIndex += 1
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 15),
            presentationTimeStamp: CMTime(value: frameIndex, timescale: 15),
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: buffer,
            formatDescription: formatDescription,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        )
        guard let sb = sampleBuffer else { return }
        if displayLayer.status == .failed { displayLayer.flush() }
        displayLayer.enqueue(sb)
    }

    // MARK: AVPictureInPictureControllerDelegate

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async { self.isActive = true }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async { self.isActive = false }
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        DispatchQueue.main.async { self.isActive = false }
    }

    // MARK: AVPictureInPictureSampleBufferPlaybackDelegate

    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        !isPlaying
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {
        DispatchQueue.main.async { self.isPlaying = playing }
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) { }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

// MARK: - Floating mode screen

struct FloatingModeView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var pip = PiPPrompter()

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "pip")
                    .font(.system(size: 52, weight: .semibold))
                    .foregroundColor(.orange)
                Text("Floating Mode")
                    .font(.title.bold())
                Text("The script floats in a Picture in Picture window on top of other apps — the Camera app, live streaming apps, video calls and more.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 26)

                if let script = store.currentScript {
                    VStack(spacing: 6) {
                        Text(script.displayTitle)
                            .font(.headline)
                            .lineLimit(1)
                        Text(script.snippet)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(3)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 24)
                }

                Button {
                    if pip.isActive {
                        pip.stop()
                    } else if let script = store.currentScript {
                        pip.start(text: script.scriptPlainText)
                    }
                } label: {
                    Label(pip.isActive ? "Stop Floating Script" : "Start Floating Script", systemImage: pip.isActive ? "stop.fill" : "pip.enter")
                        .font(.headline)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 14)
                        .background(Color.orange)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)

                Text(pip.isActive
                     ? "Floating now — switch apps or press the home button and the script keeps floating. Use the window controls to pause or close it."
                     : "Starts a Picture in Picture window. Use its controls to pause or close it.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 26)

                if !pip.supported {
                    Text("Picture in Picture is not supported on this device.")
                        .font(.footnote)
                        .foregroundColor(.red)
                }
                Spacer()
            }
            .padding(.top, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Floating Mode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        pip.stop()
                        dismiss()
                    }
                }
            }
        }
    }
}

extension Script {
    /// The script text as plain paragraphs (used by floating mode).
    var scriptPlainText: String {
        let paragraphs = ScriptText.paragraphs(for: self)
        return paragraphs.isEmpty ? body : paragraphs.joined(separator: "\n\n")
    }
}
