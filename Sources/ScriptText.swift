import SwiftUI
import UIKit

// MARK: - Reading text out of a Script

enum ScriptText {
    static let activeColor = UIColor(red: 0.48, green: 0.96, blue: 0.28, alpha: 1)

    /// Paragraph strings of the script (empty paragraphs removed).
    static func paragraphs(for script: Script) -> [String] {
        let ns = plainOrRTFString(script) as NSString
        var out: [String] = []
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byParagraphs) { substring, _, _, _ in
            if let s = substring, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                out.append(s)
            }
        }
        return out
    }

    private static func plainOrRTFString(_ script: Script) -> String {
        if let data = script.richRTF,
           let attr = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil),
           attr.length > 0 {
            return attr.string
        }
        return script.body
    }

    /// NSAttributedString used by the editor preview / prompter.
    static func nsAttributed(for script: Script, fontSize: CGFloat?) -> NSAttributedString {
        let weight: UIFont.Weight = fontSize == nil ? .regular : .bold
        let baseFont = UIFont.systemFont(ofSize: fontSize ?? 17, weight: weight)
        if let data = script.richRTF,
           let attr = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil),
           attr.length > 0 {
            let m = NSMutableAttributedString(attributedString: attr)
            if let fontSize = fontSize {
                let full = NSRange(location: 0, length: m.length)
                m.enumerateAttribute(.font, in: full) { value, range, _ in
                    let old = (value as? UIFont) ?? baseFont
                    let italic = old.fontDescriptor.symbolicTraits.contains(.traitItalic)
                    var font = UIFont.systemFont(ofSize: fontSize, weight: .bold)
                    if italic, let desc = font.fontDescriptor.withSymbolicTraits([.traitBold, .traitItalic]) {
                        font = UIFont(descriptor: desc, size: fontSize)
                    }
                    m.addAttribute(.font, value: font, range: range)
                }
            }
            return m
        }
        return NSAttributedString(string: script.body, attributes: [.font: baseFont, .foregroundColor: UIColor.white])
    }

    /// One AttributedString per paragraph, ready for the scrolling prompter.
    static func prompterParagraphs(for script: Script, fontSize: CGFloat, activeParagraph: Int?) -> [AttributedString] {
        let ns = NSMutableAttributedString(attributedString: nsAttributed(for: script, fontSize: fontSize))
        let full = NSRange(location: 0, length: ns.length)
        ns.enumerateAttribute(.foregroundColor, in: full) { value, range, _ in
            if value == nil {
                ns.addAttribute(.foregroundColor, value: UIColor.white, range: range)
            }
        }

        // Collect non-empty paragraph ranges.
        var ranges: [NSRange] = []
        (ns.string as NSString).enumerateSubstrings(in: full, options: .byParagraphs) { substring, subRange, _, _ in
            if let s = substring, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ranges.append(subRange)
            }
        }
        if let active = activeParagraph, active >= 0, active < ranges.count {
            ns.addAttribute(.foregroundColor, value: activeColor, range: ranges[active])
        }
        return ranges.map { AttributedString(ns.attributedSubstring(from: $0)) }
    }
}

// MARK: - Layout metrics for scrolling

struct PrompterMetrics {
    let paragraphHeights: [CGFloat]
    let paragraphSpacing: CGFloat

    var paragraphTops: [CGFloat] {
        var tops: [CGFloat] = []
        var y: CGFloat = 0
        for h in paragraphHeights {
            tops.append(y)
            y += h + paragraphSpacing
        }
        return tops
    }

    var totalHeight: CGFloat {
        paragraphHeights.reduce(0, +) + paragraphSpacing * CGFloat(max(0, paragraphHeights.count - 1))
    }

    func activeParagraph(at offset: CGFloat) -> Int? {
        let tops = paragraphTops
        for (i, top) in tops.enumerated() {
            let h = paragraphHeights[i]
            if offset >= top - 6 && offset < top + max(h, 1) {
                return i
            }
        }
        return nil
    }

    static func measure(paragraphs: [String], fontSize: CGFloat, width: CGFloat, paragraphSpacing: CGFloat) -> PrompterMetrics {
        let font = UIFont.systemFont(ofSize: fontSize, weight: .bold)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: style]
        let heights: [CGFloat] = paragraphs.map { p in
            let text = p.isEmpty ? " " : p
            let rect = (text as NSString).boundingRect(
                with: CGSize(width: max(20, width), height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attrs,
                context: nil
            )
            return ceil(rect.height) + 6
        }
        return PrompterMetrics(paragraphHeights: heights, paragraphSpacing: paragraphSpacing)
    }
}

// MARK: - Rich text editor (UITextView wrapper)

struct RichTextEditor: UIViewRepresentable {
    @Binding var text: String
    @Binding var rtfData: Data?
    var fontSize: CGFloat = 17
    var onReady: ((UITextView) -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.delegate = context.coordinator
        tv.backgroundColor = .clear
        tv.textColor = .label
        tv.font = UIFont.systemFont(ofSize: fontSize)
        tv.alwaysBounceVertical = true
        tv.textContainerInset = UIEdgeInsets(top: 10, left: 4, bottom: 16, right: 4)
        tv.autocorrectionType = .yes
        if let data = rtfData,
           let attr = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil),
           attr.length > 0 {
            tv.attributedText = attr
        } else {
            tv.text = text
            tv.font = UIFont.systemFont(ofSize: fontSize)
        }
        context.coordinator.textView = tv
        onReady?(tv)
        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if !uiView.isFirstResponder && uiView.text != text {
            uiView.text = text
            uiView.font = UIFont.systemFont(ofSize: fontSize)
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: RichTextEditor
        weak var textView: UITextView?

        init(_ parent: RichTextEditor) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text ?? ""
            if let rtf = textView.attributedText.rtfData() {
                parent.rtfData = rtf
            }
        }
    }
}

extension NSAttributedString {
    func rtfData() -> Data? {
        try? data(from: NSRange(location: 0, length: length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }
}

enum RichTextAction {
    case bold
    case italic
    case underline
    case color(UIColor)

    func apply(to textView: UITextView) {
        var range = textView.selectedRange
        let attr = textView.attributedText ?? NSAttributedString()
        let defaultSize = (textView.typingAttributes[.font] as? UIFont)?.pointSize ?? textView.font?.pointSize ?? 17

        if range.length == 0 {
            var attrs = textView.typingAttributes
            var font = (attrs[.font] as? UIFont) ?? UIFont.systemFont(ofSize: defaultSize)
            switch self {
            case .bold:
                font = RichTextAction.toggle(font, trait: .traitBold)
                attrs[.font] = font
            case .italic:
                font = RichTextAction.toggle(font, trait: .traitItalic)
                attrs[.font] = font
            case .underline:
                let on = (attrs[.underlineStyle] as? Int) == NSUnderlineStyle.single.rawValue
                if on {
                    attrs.removeValue(forKey: .underlineStyle)
                } else {
                    attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                }
            case .color(let c):
                attrs[.foregroundColor] = c
            }
            textView.typingAttributes = attrs
            return
        }

        if range.location + range.length > attr.length {
            range = NSRange(location: 0, length: attr.length)
        }
        guard range.length > 0 else { return }

        let mutable = NSMutableAttributedString(attributedString: attr)
        let currentFont = (attr.attribute(.font, at: range.location, effectiveRange: nil) as? UIFont) ?? UIFont.systemFont(ofSize: defaultSize)
        switch self {
        case .bold:
            let toggled = RichTextAction.toggle(currentFont, trait: .traitBold)
            mutable.addAttribute(.font, value: toggled, range: range)
        case .italic:
            let toggled = RichTextAction.toggle(currentFont, trait: .traitItalic)
            mutable.addAttribute(.font, value: toggled, range: range)
        case .underline:
            let current = (attr.attribute(.underlineStyle, at: range.location, effectiveRange: nil) as? Int) ?? 0
            if current == NSUnderlineStyle.single.rawValue {
                mutable.removeAttribute(.underlineStyle, range: range)
            } else {
                mutable.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            }
        case .color(let c):
            mutable.addAttribute(.foregroundColor, value: c, range: range)
        }
        textView.attributedText = mutable
        textView.selectedRange = range
        textView.delegate?.textViewDidChange?(textView)
    }

    private static func toggle(_ font: UIFont, trait: UIFontDescriptor.SymbolicTraits) -> UIFont {
        var traits = font.fontDescriptor.symbolicTraits
        if traits.contains(trait) {
            traits.remove(trait)
        } else {
            traits.insert(trait)
        }
        let size = font.pointSize
        let base = UIFont.systemFont(ofSize: size)
        if let desc = base.fontDescriptor.withSymbolicTraits(traits) {
            return UIFont(descriptor: desc, size: size)
        }
        return base
    }
}
