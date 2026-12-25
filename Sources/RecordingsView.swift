import SwiftUI
import AVFoundation
import AVKit
import Photos
import PhotosUI
import UIKit

// MARK: - Share sheet wrapper

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Recordings list

struct RecordingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Recording? = nil

    var body: some View {
        NavigationStack {
            Group {
                if store.recordings.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "video.slash")
                            .font(.system(size: 44))
                            .foregroundColor(.secondary)
                        Text("No recordings yet")
                            .font(.headline)
                        Text("Close this and tap the red button on the prompter to record a video.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(store.recordings) { rec in
                            Button {
                                selected = rec
                            } label: {
                                RecordingRow(recording: rec)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    store.deleteRecording(rec)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Recordings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(item: $selected) { rec in
                NavigationStack {
                    RecordingEditorView(recording: rec)
                        .environmentObject(store)
                }
            }
        }
    }
}

struct RecordingRow: View {
    let recording: Recording
    @State private var thumb: UIImage? = nil

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.black)
                if let thumb = thumb {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "video")
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .frame(width: 84, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text(recording.scriptTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text("\(recording.duration.clockString) · \(recording.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
        .onAppear(perform: loadThumb)
    }

    private func loadThumb() {
        guard thumb == nil else { return }
        let url = recording.url
        DispatchQueue.global(qos: .userInitiated).async {
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 336, height: 224)
            if let cg = try? generator.copyCGImage(at: CMTime(seconds: 0.3, preferredTimescale: 600), actualTime: nil) {
                let image = UIImage(cgImage: cg)
                DispatchQueue.main.async { thumb = image }
            }
        }
    }
}

// MARK: - Recording editor

struct RecordingEditorView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let recording: Recording

    @State private var player: AVPlayer? = nil
    @State private var didSetup = false

    @State private var trimStart: Double = 0
    @State private var trimEnd: Double = 0
    @State private var aspect: AspectRatio = .original

    @State private var logoItem: PhotosPickerItem? = nil
    @State private var logoImage: UIImage? = nil
    @State private var logoCorner: OverlayCorner = .topRight
    @State private var logoScale: Double = 0.18
    @State private var logoOpacity: Double = 0.9

    @State private var overlayText: String = ""
    @State private var textCorner: OverlayCorner = .bottom

    @State private var burnCaptions: Bool = true
    @State private var cues: [CaptionCue] = []

    @State private var musicChoice: String = "none"
    @State private var musicVolume: Double = 0.25

    @State private var isExporting = false
    @State private var exportProgress: Double = 0
    @State private var exportError: String? = nil
    @State private var exportedURL: URL? = nil
    @State private var savedToPhotos = false

    @State private var shareItems: [Any] = []
    @State private var showShareSheet = false

    private let musicIDs = ["none", "ambient", "upbeat", "corporate"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                previewCard
                trimCard
                aspectCard
                logoCard
                textCard
                captionsCard
                musicCard
                exportCard
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Edit Video")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Close") { dismiss() }
            }
        }
        .onAppear(perform: setup)
        .onChange(of: logoItem) { item in loadLogo(item) }
        .onChange(of: trimStart) { value in
            if value > trimEnd - 0.2 { trimStart = max(0, trimEnd - 0.2) }
        }
        .onChange(of: trimEnd) { value in
            if value < trimStart + 0.2 { trimEnd = min(recording.duration, trimStart + 0.2) }
        }
        .sheet(isPresented: $showShareSheet) {
            ActivityView(items: shareItems)
        }
    }

    // MARK: Cards

    private var previewCard: some View {
        VStack(spacing: 10) {
            if let player = player {
                VideoPlayer(player: player)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .onAppear { player.play() }
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.black)
                    .frame(height: 210)
            }
            HStack {
                Text(recording.scriptTitle)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(recording.duration.clockString)
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }
        }
    }

    private var trimCard: some View {
        card("Trim") {
            VStack(spacing: 8) {
                HStack {
                    Text("Start")
                    Spacer()
                    Text(trimStart.clockString).monospacedDigit().foregroundColor(.secondary)
                }
                Slider(value: $trimStart, in: 0...max(0.1, recording.duration - 0.2), step: 0.1)

                HStack {
                    Text("End")
                    Spacer()
                    Text(trimEnd.clockString).monospacedDigit().foregroundColor(.secondary)
                }
                Slider(value: $trimEnd, in: 0.2...max(0.2, recording.duration), step: 0.1)

                Text("Clip length: \(max(0.1, trimEnd - trimStart).clockString)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var aspectCard: some View {
        card("Resize") {
            Picker("Aspect ratio", selection: $aspect) {
                ForEach(AspectRatio.allCases) { ratio in
                    Text(ratio.title).tag(ratio)
                }
            }
            .pickerStyle(.menu)
            Text("Portrait, landscape or square — the video is cropped to fill the frame.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private var logoCard: some View {
        card("Logo overlay") {
            HStack(spacing: 12) {
                PhotosPicker(selection: $logoItem, matching: .images) {
                    Label(logoImage == nil ? "Choose logo" : "Change logo", systemImage: "photo")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Color.orange.opacity(0.18))
                        .foregroundColor(.orange)
                        .clipShape(Capsule())
                }
                if let image = logoImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    Button {
                        logoImage = nil
                        logoItem = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            if logoImage != nil {
                Picker("Position", selection: $logoCorner) {
                    ForEach(OverlayCorner.logoOptions) { corner in
                        Text(corner.title).tag(corner)
                    }
                }
                .pickerStyle(.segmented)

                HStack {
                    Text("Size").font(.subheadline)
                    Slider(value: $logoScale, in: 0.06...0.45)
                    Text("\(Int(logoScale * 100))%").font(.caption.monospacedDigit()).frame(width: 44, alignment: .trailing)
                }
                HStack {
                    Text("Opacity").font(.subheadline)
                    Slider(value: $logoOpacity, in: 0.1...1.0)
                    Text("\(Int(logoOpacity * 100))%").font(.caption.monospacedDigit()).frame(width: 44, alignment: .trailing)
                }
            } else {
                Text("Pick an image from your library. It is burned into the exported video at the corner you choose.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var textCard: some View {
        card("Add text") {
            TextField("Text shown on the video", text: $overlayText)
                .textFieldStyle(.roundedBorder)
            if !overlayText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Picker("Position", selection: $textCorner) {
                    ForEach(OverlayCorner.textOptions) { corner in
                        Text(corner.title).tag(corner)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var captionsCard: some View {
        card("Captions") {
            Toggle("Auto captions (timed from script)", isOn: $burnCaptions)
            if burnCaptions && !cues.isEmpty {
                Text("\(cues.count) caption cues — synced to how long the script takes to read")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if let first = cues.first {
                    Text("\"\(first.text)\" …")
                        .font(.caption.italic())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            } else if burnCaptions {
                Text("No script text was saved with this recording, so there are no captions.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Button {
                exportSRT()
            } label: {
                Label("Export .srt", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.orange)
            }
            .buttonStyle(.plain)
        }
    }

    private var musicCard: some View {
        card("Background music") {
            Picker("Music", selection: $musicChoice) {
                ForEach(musicIDs, id: \.self) { id in
                    Text(musicTitle(id)).tag(id)
                }
            }
            .pickerStyle(.segmented)
            if musicChoice != "none" {
                HStack {
                    Text("Volume").font(.subheadline)
                    Slider(value: $musicVolume, in: 0.05...0.8)
                    Text("\(Int(musicVolume * 100))%").font(.caption.monospacedDigit()).frame(width: 44, alignment: .trailing)
                }
            }
        }
    }

    private var exportCard: some View {
        card("Export") {
            Button {
                runExport()
            } label: {
                HStack(spacing: 8) {
                    Spacer()
                    if isExporting {
                        ProgressView().tint(.white)
                    }
                    Text(isExporting ? "Exporting \(Int(exportProgress * 100))%" : "Export Video")
                        .font(.headline)
                    Spacer()
                }
                .padding(.vertical, 14)
                .background(Color.orange.opacity(isExporting ? 0.6 : 1))
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(isExporting)

            if let error = exportError {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            }

            if let url = exportedURL {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Exported: \(url.lastPathComponent)", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.green)
                        .lineLimit(1)
                    HStack(spacing: 10) {
                        Button {
                            shareItems = [url]
                            showShareSheet = true
                        } label: {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Color(.tertiarySystemFill))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            saveToPhotos(url)
                        } label: {
                            Label(savedToPhotos ? "Saved ✓" : "Save to Photos", systemImage: "square.and.arrow.down")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Color(.tertiarySystemFill))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(savedToPhotos)
                    }
                }
            }
        }
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Logic

    private func musicTitle(_ id: String) -> String {
        switch id {
        case "ambient": return "Ambient"
        case "upbeat": return "Upbeat"
        case "corporate": return "Corporate"
        default: return "None"
        }
    }

    private func setup() {
        guard !didSetup else { return }
        didSetup = true
        trimStart = 0
        trimEnd = max(0.2, recording.duration)
        cues = CaptionBuilder.cues(from: recording.scriptBody, duration: recording.duration)
        player = AVPlayer(url: recording.url)
    }

    private func loadLogo(_ item: PhotosPickerItem?) {
        guard let item = item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                DispatchQueue.main.async { logoImage = image }
            }
        }
    }

    private func exportSRT() {
        guard !cues.isEmpty else {
            exportError = "There is no script text to turn into captions."
            return
        }
        let content = CaptionBuilder.srt(from: cues)
        let name = "captions-\(recording.id.uuidString.prefix(8)).srt"
        let url = AppPaths.exports.appendingPathComponent(name)
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            shareItems = [url]
            showShareSheet = true
        } catch {
            exportError = error.localizedDescription
        }
    }

    private func runExport() {
        guard !isExporting else { return }
        let options = ExportOptions(
            trimStart: trimStart,
            trimEnd: trimEnd,
            aspect: aspect,
            logo: logoImage,
            logoCorner: logoCorner,
            logoScale: CGFloat(logoScale),
            logoOpacity: CGFloat(logoOpacity),
            overlayText: overlayText.trimmingCharacters(in: .whitespacesAndNewlines),
            textCorner: textCorner,
            captions: burnCaptions ? cues : [],
            musicName: musicChoice == "none" ? nil : musicChoice,
            musicVolume: Float(musicVolume)
        )
        isExporting = true
        exportProgress = 0
        exportError = nil
        exportedURL = nil
        savedToPhotos = false

        Task {
            do {
                let url = try await VideoExporter.export(source: recording.url, options: options) { progress in
                    DispatchQueue.main.async { exportProgress = progress }
                }
                DispatchQueue.main.async {
                    exportedURL = url
                    isExporting = false
                    exportProgress = 1
                }
            } catch {
                DispatchQueue.main.async {
                    exportError = error.localizedDescription
                    isExporting = false
                }
            }
        }
    }

    private func saveToPhotos(_ url: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    exportError = "Photo library access denied. Allow it in Settings → Teleprompter."
                }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { success, error in
                DispatchQueue.main.async {
                    if success {
                        savedToPhotos = true
                    } else {
                        exportError = error?.localizedDescription ?? "Could not save to Photos."
                    }
                }
            }
        }
    }
}
