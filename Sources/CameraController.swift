import AVFoundation
import UIKit
import SwiftUI

final class CameraController: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.q1ms.teleprompter.camera")
    private let movieOutput = AVCaptureMovieFileOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var isConfigured = false

    @Published var isRunning = false
    @Published var isRecording = false
    @Published var isFrontCamera = true
    @Published var errorMessage: String? = nil
    @Published var recordingDuration: TimeInterval = 0
    @Published var lastRecordingURL: URL? = nil
    @Published var lastRecordingDuration: TimeInterval = 0

    private var durationTimer: Timer?
    private var recordStart: Date?

    // MARK: Permissions + lifecycle

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            requestAudioIfNeeded()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard granted else {
                    DispatchQueue.main.async { self?.errorMessage = "Camera access is required. Enable it in Settings → Teleprompter." }
                    return
                }
                self?.requestAudioIfNeeded()
            }
        default:
            DispatchQueue.main.async { self.errorMessage = "Camera access is denied. Enable it in Settings → Teleprompter." }
        }
    }

    private func requestAudioIfNeeded() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in self?.configureAndRun() }
        } else {
            configureAndRun()
        }
    }

    private func configureAndRun() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.isConfigured {
                self.configure()
                self.isConfigured = true
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            DispatchQueue.main.async { self.isRunning = true }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .high

        let preferredPosition: AVCaptureDevice.Position = UserDefaults.standard.bool(forKey: SettingsKeys.frontCamera) ? .front : .back
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: preferredPosition)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(for: .video),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
            videoInput = input
            let isFront = device.position == .front
            DispatchQueue.main.async { self.isFrontCamera = isFront }
        }

        if let mic = AVCaptureDevice.default(for: .audio),
           let input = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(input) {
            session.addInput(input)
            audioInput = input
        }

        if session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
            if let conn = movieOutput.connection(with: .video) {
                if conn.isVideoMirroringSupported {
                    conn.isVideoMirrored = (videoInput?.device.position == .front)
                }
                if conn.isVideoOrientationSupported {
                    conn.videoOrientation = .portrait
                }
            }
            movieOutput.maxRecordedDuration = CMTime(seconds: 60 * 30, preferredTimescale: 600)
        }
        session.commitConfiguration()
    }

    // MARK: Camera controls

    func switchCamera() {
        sessionQueue.async { [weak self] in
            guard let self = self, let current = self.videoInput else { return }
            let newPosition: AVCaptureDevice.Position = current.device.position == .front ? .back : .front
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: newPosition),
                  let newInput = try? AVCaptureDeviceInput(device: device) else { return }
            self.session.beginConfiguration()
            self.session.removeInput(current)
            if self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.videoInput = newInput
            } else {
                self.session.addInput(current)
            }
            if let conn = self.movieOutput.connection(with: .video), conn.isVideoMirroringSupported {
                conn.isVideoMirrored = (newPosition == .front)
            }
            self.session.commitConfiguration()
            DispatchQueue.main.async { self.isFrontCamera = (newPosition == .front) }
        }
    }

    func updateVideoOrientation(_ orientation: AVCaptureVideoOrientation) {
        sessionQueue.async { [weak self] in
            guard let self = self, !self.movieOutput.isRecording else { return }
            if let conn = self.movieOutput.connection(with: .video), conn.isVideoOrientationSupported {
                conn.videoOrientation = orientation
            }
        }
    }

    func focus(at devicePoint: CGPoint) {
        guard let device = videoInput?.device else { return }
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func setZoom(_ factor: CGFloat) {
        guard let device = videoInput?.device else { return }
        sessionQueue.async {
            let clamped = max(1.0, min(factor, min(device.activeFormat.videoMaxZoomFactor, 8.0)))
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
            } catch { }
        }
    }

    // MARK: Recording

    func startRecording() {
        guard !movieOutput.isRecording else { return }
        let url = AppPaths.recordings.appendingPathComponent("rec-\(UUID().uuidString).mov")
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.session.isRunning { self.session.startRunning() }
            if self.movieOutput.connection(with: .video)?.isVideoOrientationSupported == true,
               let conn = self.movieOutput.connection(with: .video) {
                conn.videoOrientation = Self.currentOrientation()
            }
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
        }
        DispatchQueue.main.async {
            self.isRecording = true
            self.recordingDuration = 0
            self.recordStart = Date()
            self.durationTimer?.invalidate()
            self.durationTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                guard let self = self, let start = self.recordStart else { return }
                self.recordingDuration = Date().timeIntervalSince(start)
            }
        }
    }

    func stopRecording() {
        guard movieOutput.isRecording else { return }
        movieOutput.stopRecording()
    }

    private static func currentOrientation() -> AVCaptureVideoOrientation {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let interface = scenes.first?.interfaceOrientation ?? .portrait
        switch interface {
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        case .portraitUpsideDown: return .portraitUpsideDown
        default: return .portrait
        }
    }

    // MARK: AVCaptureFileOutputRecordingDelegate

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async {
            self.durationTimer?.invalidate()
            self.durationTimer = nil
            let dur = self.recordStart.map { Date().timeIntervalSince($0) } ?? self.recordingDuration
            self.recordStart = nil
            self.isRecording = false
            self.lastRecordingDuration = dur
            self.lastRecordingURL = outputFileURL
        }
    }
}

// MARK: - SwiftUI preview of the camera feed

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        if uiView.videoPreviewLayer.session !== session {
            uiView.videoPreviewLayer.session = session
        }
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}
