import Foundation

// MARK: - Script

struct Script: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String = ""
    var body: String = ""
    /// Rich-text (RTF) version of the script, if the user formatted it.
    var richRTF: Data? = nil
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        let firstLine = body.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled Script" : String(trimmed.prefix(40))
    }

    var wordCount: Int {
        body.split { $0.isWhitespace || $0.isNewline }.count
    }

    var characterCount: Int { body.count }

    /// Rough reading time at ~150 words per minute.
    var estimatedDuration: TimeInterval {
        max(1, Double(wordCount) / 150.0 * 60.0)
    }

    var snippet: String {
        let flat = body
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return flat.isEmpty ? "No text yet" : flat
    }
}

extension Script {
    static let sample = Script(
        title: "Welcome to Teleprompter",
        body: """
        Hello and welcome to today's video where I will show you how to record a professional video using just your phone.

        Reading from a script while looking straight into the camera helps you connect with your audience. They won't know you're reading from a prompt.

        Tap the red button to record. Use the plus and minus buttons to change the scrolling speed, and tap Scripts to write or choose another script.

        Everything is unlocked: unlimited scripts, logos, music, captions, floating mode and the AI script writer.

        Thanks for watching, and happy recording!
        """
    )
}

// MARK: - Recording

struct Recording: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var fileName: String
    var createdAt: Date = Date()
    var duration: TimeInterval
    var scriptTitle: String
    var scriptBody: String

    var url: URL { AppPaths.recordings.appendingPathComponent(fileName) }
}

// MARK: - Paths

enum AppPaths {
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    static var recordings: URL { ensure(documents.appendingPathComponent("Recordings", isDirectory: true)) }
    static var exports: URL { ensure(documents.appendingPathComponent("Exports", isDirectory: true)) }

    @discardableResult
    static func ensure(_ url: URL) -> URL {
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }
}

// MARK: - Premium

/// The real app sells Premium as a subscription. In this clone everything is unlocked.
enum Premium {
    static let isUnlocked = true

    struct Feature: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let detail: String
    }

    static let features: [Feature] = [
        Feature(icon: "infinity", title: "Unlimited script length",
                detail: "Write scripts of any length — the free version stops at 750 characters."),
        Feature(icon: "photo", title: "Logo overlay",
                detail: "Add your logo or any image to your video and pick its position."),
        Feature(icon: "music.note", title: "Background music",
                detail: "Overlay royalty-free music on your recordings."),
        Feature(icon: "pip", title: "Floating mode",
                detail: "Float the script on top of other apps using Picture in Picture."),
        Feature(icon: "captions.bubble", title: "Enhanced captions",
                detail: "Timed captions burned into your video, exportable as an .srt file."),
        Feature(icon: "wand.and.stars", title: "Eric — AI script writer",
                detail: "Generate and rewrite scripts with AI.")
    ]
}

// MARK: - App-wide settings

enum SettingsKeys {
    static let fontSize = "tp.fontSize"
    static let scrollSpeed = "tp.scrollSpeed"
    static let mirrorScript = "tp.mirrorScript"
    static let countdown = "tp.countdown"
    static let autoStop = "tp.autoStop"
    static let showGrid = "tp.showGrid"
    static let frontCamera = "tp.frontCamera"
}

extension UserDefaults {
    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            SettingsKeys.fontSize: 34.0,
            SettingsKeys.scrollSpeed: 70.0,
            SettingsKeys.mirrorScript: false,
            SettingsKeys.countdown: 3,
            SettingsKeys.autoStop: true,
            SettingsKeys.showGrid: false,
            SettingsKeys.frontCamera: true
        ])
    }
}

// MARK: - Small helpers

extension TimeInterval {
    var clockString: String {
        let total = Int(self.rounded())
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }
}
