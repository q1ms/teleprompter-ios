import SwiftUI
import AVFoundation
import UIKit

// MARK: - Layout

struct PrompterLayout {
    let size: CGSize

    var isLandscape: Bool { size.width > size.height }
    var barWidth: CGFloat { 66 }

    /// The translucent script panel, in the GeometryReader's coordinate space.
    var boxRect: CGRect {
        if isLandscape {
            let w = min(size.width * 0.46, 560)
            return CGRect(x: 10, y: 54, width: w, height: max(120, size.height - 64))
        } else {
            let h = max(180, size.height * 0.36)
            return CGRect(x: 8, y: 8, width: max(120, size.width - barWidth - 16), height: h)
        }
    }

    var textWidth: CGFloat { max(60, boxRect.width - 36) }
    var readingY: CGFloat { boxRect.height * 0.30 }
    var controlsY: CGFloat { isLandscape ? 8 : boxRect.maxY + 10 }
}

// MARK: - Prompter screen

struct PrompterView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var camera = CameraController()

    @AppStorage(SettingsKeys.fontSize) private var fontSize: Double = 34
    @AppStorage(SettingsKeys.scrollSpeed) private var speed: Double = 70
    @AppStorage(SettingsKeys.mirrorScript) private var mirrorScript = false
    @AppStorage(SettingsKeys.countdown) private var countdownSetting = 3
    @AppStorage(SettingsKeys.autoStop) private var autoStop = true
    @AppStorage(SettingsKeys.showGrid) private var showGrid = false

    @State private var isPlaying = false
    @State private var scrollOffset: CGFloat = 0
    @State private var activeParagraph: Int? = nil

    @State private var showScripts = false
    @State private var showSettings = false
    @State private var showRecordings = false
    @State private var showAI = false
    @State private var showFloating = false
    @State private var editingRecording: Recording? = nil
    @State private var selectedRecordingForEditor: Recording? = nil

    @State private var countdown: Int? = nil
    @State private var hudText: String? = nil
    @State private var showPermissionAlert = false

    private let timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geo in
            let layout = PrompterLayout(size: geo.size)
            let script = store.currentScript ?? Script.sample
            let paragraphs = ScriptText.paragraphs(for: script)
            let spacing = CGFloat(fontSize) * 0.55
            let metrics = PrompterMetrics.measure(paragraphs: paragraphs, fontSize: CGFloat(fontSize), width: layout.textWidth, paragraphSpacing: spacing)

            ZStack(alignment: .topLeading) {
                Color.black
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()

                if showGrid {
                    GridOverlay()
                        .allowsHitTesting(false)
                }

                PrompterScriptLayer(
                    script: script,
                    fontSize: CGFloat(fontSize),
                    metrics: metrics,
                    scrollOffset: scrollOffset,
                    layout: layout,
                    mirror: mirrorScript,
                    activeParagraph: activeParagraph
                )

                secondaryControls(layout: layout)
                speedSlider(layout: layout)
                controlBar()

                if let value = countdown {
                    CountdownOverlay(value: value)
                }
                if let hud = hudText {
                    hudView(hud)
                }
                if camera.isRecording {
                    recordingBadge()
                }
            }
            .onReceive(timer) { _ in tick(metrics: metrics) }
            .onChange(of: geo.size) { newSize in updateOrientation(newSize) }
        }
        .ignoresSafeArea(.keyboard)
        .persistentSystemOverlays(.hidden)
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
        .onChange(of: store.currentScriptID) { _ in resetScroll() }
        .onChange(of: fontSize) { _ in resetScroll() }
        .onChange(of: camera.lastRecordingURL) { url in handleFinishedRecording(url) }
        .onChange(of: camera.errorMessage) { message in
            if message != nil { showPermissionAlert = true }
        }
        .alert("Camera Unavailable", isPresented: $showPermissionAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(camera.errorMessage ?? "")
        }
        .sheet(isPresented: $showScripts) {
            ScriptsView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showAI) {
            AIScriptWriterView { text in applyAIScript(text) }
        }
        .sheet(isPresented: $showRecordings) {
            RecordingsView()
                .environmentObject(store)
        }
        .fullScreenCover(isPresented: $showFloating) {
            FloatingModeView()
                .environmentObject(store)
        }
        .sheet(item: $editingRecording) { rec in
            NavigationStack {
                RecordingEditorView(recording: rec)
                    .environmentObject(store)
            }
        }
    }

    // MARK: - Playback engine

    private func tick(metrics: PrompterMetrics) {
        guard isPlaying, countdown == nil else { return }
        let maxOffset = metrics.totalHeight + 4
        if scrollOffset >= maxOffset {
            scrollOffset = 0
            activeParagraph = nil
        }
        let next = scrollOffset + CGFloat(speed) / 60.0
        if next >= maxOffset {
            scrollOffset = maxOffset
            activeParagraph = nil
            isPlaying = false
            if autoStop && camera.isRecording {
                camera.stopRecording()
            }
            return
        }
        scrollOffset = next
        let active = metrics.activeParagraph(at: scrollOffset)
        if active != activeParagraph {
            activeParagraph = active
        }
    }

    private func resetScroll() {
        scrollOffset = 0
        activeParagraph = nil
        isPlaying = false
        if camera.isRecording {
            camera.stopRecording()
        }
    }

    private func updateOrientation(_ size: CGSize) {
        camera.updateVideoOrientation(size.width > size.height ? .landscapeRight : .portrait)
    }

    private func togglePlay() {
        isPlaying.toggle()
    }

    private func changeSpeed(by factor: Double) {
        speed = min(400, max(15, (speed * factor).rounded()))
        showHUD(String(format: "Speed %.1fx", speed / 70.0))
    }

    private func showHUD(_ text: String) {
        hudText = text
        let expected = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            if hudText == expected { hudText = nil }
        }
    }

    private func startCountdown(then action: @escaping () -> Void) {
        let total = countdownSetting
        if total <= 0 {
            action()
            return
        }
        countdown = total
        var remaining = total
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { t in
            remaining -= 1
            if remaining <= 0 {
                t.invalidate()
                countdown = nil
                action()
            } else {
                countdown = remaining
            }
        }
    }

    private func recordTapped() {
        if camera.isRecording {
            camera.stopRecording()
            return
        }
        let begin: () -> Void = {
            scrollOffset = 0
            activeParagraph = nil
            camera.startRecording()
            isPlaying = true
        }
        if countdownSetting > 0 {
            isPlaying = false
            startCountdown(then: begin)
        } else {
            begin()
        }
    }

    private func handleFinishedRecording(_ url: URL?) {
        guard let url = url else { return }
        camera.lastRecordingURL = nil
        isPlaying = false
        let script = store.currentScript ?? Script.sample
        let rec = Recording(
            fileName: url.lastPathComponent,
            duration: max(0.1, camera.lastRecordingDuration),
            scriptTitle: script.displayTitle,
            scriptBody: script.body
        )
        store.addRecording(rec)
        editingRecording = rec
    }

    private func applyAIScript(_ text: String) {
        if var current = store.currentScript {
            current.body = text
            current.richRTF = nil
            store.update(current)
        } else {
            store.addScript(Script(title: "AI Script", body: text))
        }
        resetScroll()
    }

    // MARK: - Secondary controls (top-left)

    private func secondaryControls(layout: PrompterLayout) -> some View {
        HStack(spacing: 10) {
            circleButton(icon: "arrow.triangle.2.circlepath.camera", help: "Flip camera") {
                camera.switchCamera()
            }
            circleButton(icon: "folder", help: "Recordings") {
                showRecordings = true
            }
            circleButton(icon: "wand.and.stars", help: "AI script writer") {
                showAI = true
            }
            circleButton(icon: "pip", help: "Floating mode") {
                showFloating = true
            }
            circleButton(icon: "arrow.counterclockwise", help: "Restart script") {
                resetScroll()
            }
            Spacer()
        }
        .padding(.leading, 14)
        .padding(.top, layout.controlsY)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func circleButton(icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 40, height: 40)
                .background(Color.black.opacity(0.55))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(help)
    }

    // MARK: - Vertical speed slider

    private func speedSlider(layout: PrompterLayout) -> some View {
        VerticalSpeedSlider(value: $speed, range: 15...300)
            .padding(.trailing, layout.barWidth + 10)
            .padding(.bottom, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    // MARK: - Right control bar

    private func controlBar() -> some View {
        VStack(spacing: 14) {
            Button { changeSpeed(by: 1.12) } label: {
                barIcon("plus", size: 26)
            }
            .buttonStyle(.plain)

            Button { togglePlay() } label: {
                barIcon(isPlaying ? "pause.fill" : "play.fill", size: 22)
            }
            .buttonStyle(.plain)

            Button { changeSpeed(by: 1.0 / 1.12) } label: {
                barIcon("minus", size: 26)
            }
            .buttonStyle(.plain)

            Button { recordTapped() } label: {
                ZStack {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 56, height: 56)
                    Circle()
                        .stroke(Color.white.opacity(0.9), lineWidth: 3)
                        .frame(width: 56, height: 56)
                    if camera.isRecording {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.white)
                            .frame(width: 20, height: 20)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)
            .accessibilityLabel(camera.isRecording ? "Stop recording" : "Start recording")

            Button { isPlaying = false; showScripts = true } label: {
                VStack(spacing: 4) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 20, weight: .semibold))
                    Text("Scripts")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundColor(.white)
                .frame(width: 60, height: 46)
            }
            .buttonStyle(.plain)

            Button { isPlaying = false; showSettings = true } label: {
                VStack(spacing: 4) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 20, weight: .semibold))
                    Text("Settings")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundColor(.white)
                .frame(width: 60, height: 46)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 12)
        .frame(width: 66)
        .frame(maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }

    private func barIcon(_ name: String, size: CGFloat) -> some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .bold))
            .foregroundColor(.white)
            .frame(width: 60, height: 40)
    }

    // MARK: - Overlays

    private func recordingBadge() -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color.red)
                .frame(width: 10, height: 10)
            Text(camera.recordingDuration.clockString)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.6))
        .clipShape(Capsule())
        .padding(.top, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }

    private func hudView(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color.black.opacity(0.7))
            .clipShape(Capsule())
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 12)
            .allowsHitTesting(false)
            .transition(.opacity)
    }
}

// MARK: - Scrolling script layer

struct PrompterScriptLayer: View {
    let script: Script
    let fontSize: CGFloat
    let metrics: PrompterMetrics
    let scrollOffset: CGFloat
    let layout: PrompterLayout
    let mirror: Bool
    let activeParagraph: Int?

    var body: some View {
        let rect = layout.boxRect
        let paragraphs = ScriptText.prompterParagraphs(for: script, fontSize: fontSize, activeParagraph: activeParagraph)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.45))

            VStack(alignment: .leading, spacing: metrics.paragraphSpacing) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: layout.textWidth, alignment: .leading)
                }
            }
            .frame(width: layout.textWidth, alignment: .leading)
            .offset(x: 18, y: layout.readingY - scrollOffset)
            .scaleEffect(x: mirror ? -1 : 1, y: 1, anchor: .center)
        }
        .frame(width: rect.width, height: rect.height)
        .clipped()
        .position(x: rect.midX, y: rect.midY)
        .allowsHitTesting(false)
    }
}

// MARK: - Small components

struct GridOverlay: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                let w = geo.size.width
                let h = geo.size.height
                p.move(to: CGPoint(x: w / 3, y: 0)); p.addLine(to: CGPoint(x: w / 3, y: h))
                p.move(to: CGPoint(x: 2 * w / 3, y: 0)); p.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                p.move(to: CGPoint(x: 0, y: h / 3)); p.addLine(to: CGPoint(x: w, y: h / 3))
                p.move(to: CGPoint(x: 0, y: 2 * h / 3)); p.addLine(to: CGPoint(x: w, y: 2 * h / 3))
            }
            .stroke(Color.white.opacity(0.35), lineWidth: 1)
        }
        .ignoresSafeArea()
    }
}

struct CountdownOverlay: View {
    let value: Int

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
            Text("\(value)")
                .font(.system(size: 140, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.5), radius: 12, x: 0, y: 4)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct VerticalSpeedSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        GeometryReader { geo in
            let h = max(1, geo.size.height)
            let frac = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            let clamped = min(1, max(0, frac))
            ZStack(alignment: .bottom) {
                Capsule()
                    .fill(Color.black.opacity(0.55))
                    .frame(width: 10)
                Capsule()
                    .fill(Color.green)
                    .frame(width: 10, height: max(10, h * clamped))
                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .offset(y: -(h * clamped - 9))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let f = 1 - min(1, max(0, g.location.y / h))
                        value = (range.lowerBound + Double(f) * (range.upperBound - range.lowerBound)).rounded()
                    }
            )
        }
        .frame(width: 36, height: 150)
    }
}
