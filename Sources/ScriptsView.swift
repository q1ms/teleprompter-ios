import SwiftUI
import UIKit

// MARK: - Scripts list

struct ScriptsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var editingScript: Script? = nil
    @State private var showAI = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.scripts) { script in
                        ScriptRow(script: script, isCurrent: script.id == store.currentScriptID)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                store.select(script)
                                dismiss()
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    store.delete(script)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                Button {
                                    editingScript = script
                                } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                                .tint(.orange)
                            }
                            .contextMenu {
                                Button { editingScript = script } label: { Label("Edit", systemImage: "pencil") }
                                Button { store.duplicate(script) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                                Button(role: .destructive) { store.delete(script) } label: { Label("Delete", systemImage: "trash") }
                            }
                    }
                    .onDelete { offsets in
                        offsets.map { store.scripts[$0] }.forEach { store.delete($0) }
                    }
                } header: {
                    Text("\(store.scripts.count) script\(store.scripts.count == 1 ? "" : "s") · Unlimited length unlocked")
                } footer: {
                    Text("Tap a script to read it in the prompter. Swipe left to edit or delete.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Scripts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { dismiss() }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        showAI = true
                    } label: {
                        Image(systemName: "wand.and.stars")
                    }
                    .accessibilityLabel("AI script writer")
                    Button {
                        let fresh = store.addScript(Script())
                        editingScript = fresh
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New script")
                }
            }
            .sheet(item: $editingScript) { script in
                NavigationStack {
                    ScriptEditorView(script: script)
                        .environmentObject(store)
                }
            }
            .sheet(isPresented: $showAI) {
                AIScriptWriterView { text in
                    let title = String(text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "AI Script").prefix(36)
                    store.addScript(Script(title: String(title), body: text))
                }
            }
        }
    }
}

struct ScriptRow: View {
    let script: Script
    let isCurrent: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(script.displayTitle)
                    .font(.headline)
                    .foregroundColor(.primary)
                Text(script.snippet)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Text("\(script.wordCount) words")
                    Text("·")
                    Text("\(script.characterCount) chars")
                    Text("·")
                    Text("≈ \(script.estimatedDuration.clockString)")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 8) {
                if isCurrent {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.system(size: 20))
                }
                Text("∞")
                    .font(.caption.bold())
                    .foregroundColor(.orange)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.15))
                    .clipShape(Capsule())
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Script editor

struct ScriptEditorView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Script
    @State private var showAI = false
    @State private var showImporter = false
    @State private var importError: String? = nil
    @State private var editorRef: UITextView? = nil

    init(script: Script) {
        _draft = State(initialValue: script)
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Script title", text: $draft.title)
                .font(.title3.bold())
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            Divider()
            RichTextEditor(text: $draft.body, rtfData: $draft.richRTF, fontSize: 17) { tv in
                DispatchQueue.main.async { editorRef = tv }
            }
            Divider()
            formattingBar
            Divider()
            footer
        }
        .navigationTitle("Edit Script")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Import") { showImporter = true }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") {
                    save()
                    dismiss()
                }
                .fontWeight(.semibold)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Button {
                    editorRef?.resignFirstResponder()
                } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                }
                Spacer()
                Button("Done") {
                    editorRef?.resignFirstResponder()
                }
            }
        }
        .onDisappear { save() }
        .sheet(isPresented: $showAI) {
            AIScriptWriterView { text in
                draft.body = text
                draft.richRTF = nil
                editorRef?.text = text
                editorRef?.font = UIFont.systemFont(ofSize: 17)
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.plainText, .text, .rtf], allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .alert("Import Failed", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(importError ?? "")
        }
    }

    private var formattingBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                formatButton("B", weight: .bold, action: .bold)
                formatButton("I", italic: true, action: .italic)
                formatButton("U", underline: true, action: .underline)
                Divider().frame(height: 22)
                colorDot(UIColor(red: 0.48, green: 0.96, blue: 0.28, alpha: 1))
                colorDot(UIColor(red: 1.0, green: 0.55, blue: 0.1, alpha: 1))
                colorDot(UIColor(red: 1.0, green: 0.84, blue: 0.15, alpha: 1))
                colorDot(UIColor(red: 0.95, green: 0.3, blue: 0.35, alpha: 1))
                Divider().frame(height: 22)
                Button {
                    showAI = true
                } label: {
                    Label("Eric AI", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.orange)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func formatButton(_ label: String, weight: Font.Weight = .regular, italic: Bool = false, underline: Bool = false, action: RichTextAction) -> some View {
        Button {
            if let tv = editorRef {
                action.apply(to: tv)
                draft.body = tv.text ?? draft.body
                draft.richRTF = tv.attributedText.rtfData() ?? draft.richRTF
            }
        } label: {
            Text(label)
                .font(.system(size: 16, weight: weight))
                .italic(italic)
                .underline(underline)
                .frame(width: 34, height: 34)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .foregroundColor(.primary)
        }
        .buttonStyle(.plain)
    }

    private func colorDot(_ color: UIColor) -> some View {
        Button {
            if let tv = editorRef {
                RichTextAction.color(color).apply(to: tv)
                draft.body = tv.text ?? draft.body
                draft.richRTF = tv.attributedText.rtfData() ?? draft.richRTF
            }
        } label: {
            Circle()
                .fill(Color(color))
                .frame(width: 26, height: 26)
                .overlay(Circle().stroke(Color(.separator), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Image(systemName: "infinity")
                .foregroundColor(.orange)
            Text("\(draft.characterCount) characters · \(draft.wordCount) words · ≈ \(draft.estimatedDuration.clockString) read time")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            if draft.characterCount > 750 {
                Text("PREMIUM")
                    .font(.caption2.bold())
                    .foregroundColor(.orange)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.15))
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func save() {
        if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return
        }
        store.update(draft)
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let name = url.deletingPathExtension().lastPathComponent
            if url.pathExtension.lowercased() == "rtf",
               let data = try? Data(contentsOf: url),
               let attr = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
                draft.richRTF = data
                draft.body = attr.string
                if draft.title.trimmingCharacters(in: .whitespaces).isEmpty { draft.title = name }
            } else {
                let text: String
                if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
                    text = utf8
                } else {
                    text = try String(contentsOf: url, encoding: .isoLatin1)
                }
                draft.body = text
                draft.richRTF = nil
                if draft.title.trimmingCharacters(in: .whitespaces).isEmpty { draft.title = name }
            }
        } catch {
            importError = error.localizedDescription
        }
    }
}
