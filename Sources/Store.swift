import Foundation
import SwiftUI

final class AppStore: ObservableObject {
    @Published var scripts: [Script] = []
    @Published var recordings: [Recording] = []
    @Published var currentScriptID: UUID? = nil

    private var scriptsURL: URL { AppPaths.documents.appendingPathComponent("scripts.json") }
    private var recordingsURL: URL { AppPaths.documents.appendingPathComponent("recordings.json") }

    init() {
        load()
        if scripts.isEmpty {
            scripts = [Script.sample]
            currentScriptID = scripts.first?.id
            saveScripts()
        } else if currentScriptID == nil || !scripts.contains(where: { $0.id == currentScriptID }) {
            currentScriptID = scripts.first?.id
        }
    }

    var currentScript: Script? {
        if let id = currentScriptID, let found = scripts.first(where: { $0.id == id }) {
            return found
        }
        return scripts.first
    }

    // MARK: Scripts

    @discardableResult
    func addScript(_ script: Script = Script()) -> Script {
        var s = script
        s.updatedAt = Date()
        scripts.insert(s, at: 0)
        currentScriptID = s.id
        saveScripts()
        return s
    }

    func update(_ script: Script) {
        guard let idx = scripts.firstIndex(where: { $0.id == script.id }) else { return }
        var s = script
        s.updatedAt = Date()
        scripts[idx] = s
        saveScripts()
    }

    func delete(_ script: Script) {
        scripts.removeAll { $0.id == script.id }
        if currentScriptID == script.id { currentScriptID = scripts.first?.id }
        saveScripts()
    }

    func duplicate(_ script: Script) {
        var copy = script
        copy.id = UUID()
        copy.title = script.displayTitle + " Copy"
        copy.createdAt = Date()
        copy.updatedAt = Date()
        scripts.insert(copy, at: 0)
        saveScripts()
    }

    func select(_ script: Script) {
        currentScriptID = script.id
    }

    // MARK: Recordings

    func addRecording(_ rec: Recording) {
        recordings.insert(rec, at: 0)
        saveRecordings()
    }

    func deleteRecording(_ rec: Recording) {
        try? FileManager.default.removeItem(at: rec.url)
        recordings.removeAll { $0.id == rec.id }
        saveRecordings()
    }

    // MARK: Persistence

    private func load() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: scriptsURL),
           let items = try? dec.decode([Script].self, from: data) {
            scripts = items
        }
        if let data = try? Data(contentsOf: recordingsURL),
           let items = try? dec.decode([Recording].self, from: data) {
            recordings = items.filter { FileManager.default.fileExists(atPath: AppPaths.recordings.appendingPathComponent($0.fileName).path) }
        }
    }

    private func saveScripts() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(scripts) {
            try? data.write(to: scriptsURL, options: .atomic)
        }
    }

    private func saveRecordings() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(recordings) {
            try? data.write(to: recordingsURL, options: .atomic)
        }
    }
}
