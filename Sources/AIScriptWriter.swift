import SwiftUI
import Foundation

// MARK: - Tone

enum AITone: String, CaseIterable, Identifiable {
    case friendly
    case professional
    case energetic
    case inspiring
    case educational

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .friendly:
            return "Friendly"
        case .professional:
            return "Professional"
        case .energetic:
            return "Energetic"
        case .inspiring:
            return "Inspiring"
        case .educational:
            return "Educational"
        }
    }

    var hookPhrases: [String] {
        switch self {
        case .friendly:
            return [
                "Hey everyone, I'm glad you're here, because today we're talking about %@.",
                "Welcome in, friends! Today we're taking a friendly look at %@.",
                "I've been excited to share this, because today is all about %@.",
                "Let's have a friendly chat about %@, because it's easier than it looks.",
                "Hello, friends! I'm really happy to talk with you about %@ today."
            ]
        case .professional:
            return [
                "Hello, and welcome. Today we'll take a clear, practical look at %@.",
                "Thanks for tuning in. We'll break down %@ into clear, practical takeaways.",
                "Let's start with a clear overview of %@ and the key points to remember.",
                "Today's discussion focuses on %@, and our goal is practical clarity.",
                "In this session, we'll focus on %@ and the key ideas to remember."
            ]
        case .energetic:
            return [
                "All right, let's go! Today we're diving into %@, and you'll love it.",
                "Get ready, because today we're talking about %@, and it's a good one.",
                "Yes! You're in the right place, because today is all about %@.",
                "Let's jump right in! Today we're covering %@, and it's fast, fun, and useful.",
                "Hey, welcome in! I'm fired up to talk about %@ today."
            ]
        case .inspiring:
            return [
                "Every great change starts with an idea, and today we're exploring %@.",
                "Today's topic can make a real difference, and that topic is %@.",
                "Take a moment to imagine what's possible when you truly understand %@.",
                "Today we're talking about %@, and I want you to leave feeling inspired.",
                "I'm glad you're here, because today we're exploring %@ and what it can unlock for you."
            ]
        case .educational:
            return [
                "Welcome to today's lesson, where we'll explore %@ step by step.",
                "In this session, we'll unpack %@ in a clear, easy-to-follow way.",
                "Today we'll learn about %@, starting with the basics and building from there.",
                "By the end, you'll understand the key ideas behind %@.",
                "Let's take a clear, step-by-step look at %@ and how it all fits together."
            ]
        }
    }

    var transitionPhrases: [String] {
        switch self {
        case .friendly:
            return [
                "let's start with the simple foundation behind %@.",
                "let's look at a few easy ways to bring %@ to life.",
                "let's talk about how to improve your approach to %@.",
                "let's bring it all together and find one simple plan for %@."
            ]
        case .professional:
            return [
                "let's start with the core principles behind %@.",
                "let's look at how to make %@ work in practice.",
                "let's examine how to refine your approach to %@.",
                "let's bring these ideas together into clear next steps for %@."
            ]
        case .energetic:
            return [
                "let's kick things off with the basics of %@.",
                "let's jump into how to bring %@ to life.",
                "let's talk about taking %@ to the next level.",
                "let's bring it home and make %@ work for you."
            ]
        case .inspiring:
            return [
                "let's begin with the why behind %@.",
                "let's talk about taking real steps forward with %@.",
                "let's explore how to build on %@ over time.",
                "let's bring it all together and take your next step with %@."
            ]
        case .educational:
            return [
                "let's start with the core ideas behind %@.",
                "let's walk through how to make %@ work, step by step.",
                "let's look at how to strengthen your understanding of %@.",
                "let's review what we've covered and connect it to %@."
            ]
        }
    }

    var closingPhrases: [String] {
        switch self {
        case .friendly:
            return [
                "So there you have it: a simple way to think about %@.",
                "I hope this made %@ feel a little easier and more doable.",
                "Thanks for spending this time with me as we explored %@.",
                "I hope you're leaving with a clearer view of %@.",
                "I had fun sharing these ideas about %@ with you today."
            ]
        case .professional:
            return [
                "To summarize, we've covered a practical approach to %@.",
                "I hope this overview gives you a clear starting point for %@.",
                "Thank you for your attention as we walked through %@.",
                "That concludes this overview of %@, and I hope you found it useful."
            ]
        case .energetic:
            return [
                "And that's a wrap on %@!",
                "Awesome work sticking with me through %@.",
                "We covered a lot, and now you're ready to run with %@.",
                "That was %@ in a nutshell."
            ]
        case .inspiring:
            return [
                "Remember, what you've learned about %@ can help you take your next step.",
                "I hope today's talk about %@ leaves you inspired to begin.",
                "Every small step with %@ can move you closer to your goals.",
                "Thank you for being here and for exploring %@ with me."
            ]
        case .educational:
            return [
                "To recap, we've covered the key ideas behind %@.",
                "That concludes today's lesson on %@, and I hope it feels clear.",
                "You now have the foundation for %@, and practice will make it stick.",
                "Thank you for learning with me today as we explored %@."
            ]
        }
    }
}

// MARK: - Length

enum AILength: String, CaseIterable, Identifiable {
    case short
    case medium
    case long

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .short:
            return "~30 sec"
        case .medium:
            return "~1 min"
        case .long:
            return "~2 min"
        }
    }

    var bodyPointCount: Int {
        switch self {
        case .short:
            return 2
        case .medium:
            return 3
        case .long:
            return 4
        }
    }

    var wordsPerPoint: Int {
        switch self {
        case .short:
            return 28
        case .medium:
            return 42
        case .long:
            return 60
        }
    }
}

// MARK: - Generator

struct AIScriptGenerator {
    static func generate(topic rawTopic: String, tone: AITone, length: AILength, audience rawAudience: String) -> String {
        let topic = cleaned(rawTopic, fallback: "this topic")
        let audience = cleaned(rawAudience, fallback: "your audience")

        var usedSentences = Set<String>()

        let hook = renderTopic(pick(tone.hookPhrases), topic: topic)
        let intro = render(pick(introPhrases(for: tone)), topic: topic, audience: audience)
        usedSentences.insert(hook)
        usedSentences.insert(intro)

        var paragraphs: [String] = [hook, intro]

        let pointConnectors = connectors(for: length.bodyPointCount)
        let pointRoles = roleIndices(for: length.bodyPointCount)

        for index in 0..<length.bodyPointCount {
            let roleIndex = pointRoles[index]
            let connector = pointConnectors[index]
            let transition = renderTopic(tone.transitionPhrases[roleIndex], topic: topic)
            let leadIn = connector + ", " + transition
            let paragraph = makeBodyParagraph(
                leadIn: leadIn,
                roleIndex: roleIndex,
                targetWordCount: length.wordsPerPoint,
                topic: topic,
                audience: audience,
                usedSentences: &usedSentences
            )
            paragraphs.append(paragraph)
        }

        let closing = renderTopic(pick(tone.closingPhrases), topic: topic) + " " + pick(callToActions)
        paragraphs.append(closing)

        return paragraphs.joined(separator: "\n\n")
    }

    // MARK: Intro templates

    private static func introPhrases(for tone: AITone) -> [String] {
        switch tone {
        case .friendly:
            return [
                "Hello, everyone! This video is for {{audience}}, and by the end you'll feel comfortable with %@.",
                "Hi, friends! This is for {{audience}}. Together we'll walk through %@ and share easy ideas to use today.",
                "Welcome, everyone! This session is for {{audience}}, and we'll cover %@ in a friendly, simple way.",
                "Hey, great to have you here! This is for {{audience}}, and you'll learn a simple approach to %@."
            ]
        case .professional:
            return [
                "Hello, everyone. This session is for {{audience}}, and by the end you'll have a clear understanding of %@.",
                "Welcome. Today's briefing is tailored to {{audience}}, and our goal is a practical overview of %@.",
                "Thank you for joining. This presentation is for {{audience}}, and you'll learn how to approach %@ with confidence.",
                "Thanks for joining. This session is for {{audience}}, and we'll cover the essentials of %@ step by step."
            ]
        case .energetic:
            return [
                "Hello, everyone! This video is built for {{audience}}, and by the end you'll be ready to tackle %@.",
                "Welcome in! This is for {{audience}}, and you're in the right place, because today we're covering %@.",
                "Hey, I'm glad you're here! This is for {{audience}}, and we'll break down %@ together.",
                "Welcome, welcome! Today is all about %@, and I've packed in practical tips for {{audience}}."
            ]
        case .inspiring:
            return [
                "Welcome, everyone. Today's message is for {{audience}}, and together we'll see %@ in a new light.",
                "Welcome. This message is for {{audience}}, and together we'll discover what's possible with %@.",
                "Welcome, friends. This is for {{audience}}, and by the end you'll see %@ in a new light.",
                "Hello, friends. Today's message is for {{audience}}, and we'll explore %@ so you leave feeling ready to act."
            ]
        case .educational:
            return [
                "Hello, everyone. This session is for {{audience}}, and you'll leave with a clear grasp of %@.",
                "Welcome to class! Today's lesson is for {{audience}}, and we'll explore %@ step by step.",
                "Hi, everyone. Today we'll take a close look at %@, with {{audience}} in mind.",
                "Thanks for joining. This explanation is for {{audience}}, and you'll leave with a solid grasp of %@."
            ]
        }
    }

    // MARK: Calls to action

    private static let callToActions: [String] = [
        "If you found this helpful, give it a like and subscribe.",
        "If you found this helpful, share it with someone who needs it.",
        "If you found this helpful, leave a comment below.",
        "If you found this helpful, subscribe for more.",
        "If you found this helpful, tell a friend about it."
    ]

    // MARK: Body templates

    private static let foundationTemplates: [String] = [
        "When it comes to %@, the first step is to keep things simple and clear.",
        "Start by giving {{audience}} one plain-language explanation of %@ before adding any extra detail.",
        "A strong foundation means covering the basics of %@ in a way that {{audience}} can picture right away.",
        "Before you go deeper, make sure the main idea you want {{audience}} to remember about %@ is clear and simple.",
        "Think about the first thing {{audience}} should hear, and let that shape your opening message about %@.",
        "The goal here is to make %@ feel approachable, even if someone is hearing about it for the first time.",
        "Give {{audience}} a clear starting point by explaining what they need to know about %@ and why it matters.",
        "Keep the opening simple: introduce %@, explain why it matters to {{audience}}, and preview what comes next.",
        "Use a familiar example to connect %@ to the everyday life of {{audience}}.",
        "Answer the big question early: what should {{audience}} walk away knowing about %@?",
        "Think of this first point as the anchor for everything else you'll say about %@.",
        "A simple story can help {{audience}} see the value of %@ before you share any details."
    ]

    private static let practicalTemplates: [String] = [
        "The best way to make progress with %@ is to focus on one practical step at a time.",
        "Walk {{audience}} through a simple example of %@ so they can see how it works in real life.",
        "Give {{audience}} one action they can take today, and tie it directly to %@.",
        "Break %@ into small, manageable steps so {{audience}} can stay focused and avoid feeling overwhelmed.",
        "Use a before-and-after example to show {{audience}} what a difference a clear approach to %@ can make.",
        "Show {{audience}} what to do first, what to do next, and how each step supports your message about %@.",
        "When you explain %@, replace vague advice with specific actions that {{audience}} can picture themselves doing.",
        "Share one quick win that helps {{audience}} get started with %@ right away.",
        "Make the instructions easy to follow by pairing each key idea about %@ with a concrete example.",
        "If a step feels complicated, slow down and show {{audience}} the next small step toward %@.",
        "A quick demonstration can do more than a long explanation when you're introducing %@ to {{audience}}.",
        "Keep every tip grounded in real life so {{audience}} can see how to make room for %@ in their routine."
    ]

    private static let refinementTemplates: [String] = [
        "Now let's talk about improving your approach to %@ by paying attention to the details that matter most.",
        "Help {{audience}} avoid common mistakes by pointing out what to watch for when they work on %@.",
        "Remind {{audience}} that quality matters more than speed, especially when learning something new about %@.",
        "Show {{audience}} how to keep their approach to %@ simple, consistent, and focused on what matters.",
        "If something is not working, encourage {{audience}} to pause, adjust one thing, and then return to %@ with a fresh perspective.",
        "A helpful tip is to focus on the one detail of %@ that causes the most confusion for {{audience}}.",
        "Encourage {{audience}} to ask questions and check their understanding as you move through %@.",
        "Give {{audience}} a simple rule of thumb they can remember whenever they think about %@.",
        "Point out what to avoid as clearly as what to do, because that helps {{audience}} stay on track with %@.",
        "Offer a quick troubleshooting tip so {{audience}} can work through any confusion around %@.",
        "Keep the explanation balanced by sharing one helpful shortcut and one habit that makes %@ easier to manage.",
        "Remind {{audience}} that small, steady improvements add up when it comes to %@."
    ]

    private static let finalTemplates: [String] = [
        "As you close, focus on the one message about %@ that you want {{audience}} to remember.",
        "Encourage {{audience}} to choose one small step and use what they've learned about %@ today.",
        "Tie everything back to the needs of {{audience}} so your final point about %@ feels personal and useful.",
        "End with a clear invitation for {{audience}} to try something new with %@ and see what happens.",
        "Review the main takeaways in plain language, then remind {{audience}} why the topic of %@ deserves their attention.",
        "Give {{audience}} a simple next step they can take after watching, and connect it to %@.",
        "When you wrap up %@, leave {{audience}} with one feeling, one idea, and one action to remember.",
        "A strong ending repeats the main point without adding new information, so keep the focus on %@ and {{audience}}.",
        "Help {{audience}} picture what success looks like by describing a realistic result of a better approach to %@.",
        "Finish with confidence by reminding {{audience}} that they now have a clear way to think about %@.",
        "Make the final point memorable by connecting %@ to the everyday goals of {{audience}}.",
        "Close the loop by showing {{audience}} how each idea about %@ fits together into one simple plan."
    ]

    // MARK: Helpers

    private static func templates(for roleIndex: Int) -> [String] {
        switch roleIndex {
        case 0:
            return foundationTemplates
        case 1:
            return practicalTemplates
        case 2:
            return refinementTemplates
        default:
            return finalTemplates
        }
    }

    private static func connectors(for pointCount: Int) -> [String] {
        switch pointCount {
        case 2:
            return ["First", "Finally"]
        case 3:
            return ["First", "Next", "Finally"]
        default:
            return ["First", "Second", "Next", "Finally"]
        }
    }

    private static func roleIndices(for pointCount: Int) -> [Int] {
        switch pointCount {
        case 2:
            return [0, 3]
        case 3:
            return [0, 1, 3]
        default:
            return [0, 1, 2, 3]
        }
    }

    private static func makeBodyParagraph(
        leadIn: String,
        roleIndex: Int,
        targetWordCount: Int,
        topic: String,
        audience: String,
        usedSentences: inout Set<String>
    ) -> String {
        let leadWords = wordCount(leadIn)
        let explanationTarget = max(12, targetWordCount - leadWords)
        let stopThreshold = max(8, explanationTarget - 10)
        let pool = templates(for: roleIndex).shuffled()

        var parts = [leadIn]
        var explanationWords = 0

        for template in pool {
            let sentence = render(template, topic: topic, audience: audience)
            if usedSentences.contains(sentence) {
                continue
            }
            usedSentences.insert(sentence)
            parts.append(sentence)
            explanationWords += wordCount(sentence)
            if explanationWords >= stopThreshold {
                break
            }
        }

        return parts.joined(separator: " ")
    }

    private static func pick(_ options: [String]) -> String {
        let index = Int.random(in: 0..<options.count)
        return options[index]
    }

    private static func cleaned(_ value: String, fallback: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    private static func render(_ template: String, topic: String, audience: String) -> String {
        let withAudience = template.replacingOccurrences(of: "{{audience}}", with: audience)
        return renderTopic(withAudience, topic: topic)
    }

    private static func renderTopic(_ template: String, topic: String) -> String {
        template.replacingOccurrences(of: "%@", with: topic)
    }

    private static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }
}

// MARK: - Writer View

struct AIScriptWriterView: View {
    let onUse: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var topic = ""
    @State private var audience = ""
    @State private var tone: AITone = .friendly
    @State private var length: AILength = .medium
    @State private var output = ""
    @State private var isGenerating = false

    init(onUse: @escaping (String) -> Void) {
        self.onUse = onUse
    }

    private var brandOrange: Color {
        Color(red: 1.0, green: 0.45, blue: 0.0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer(minLength: 0)
                        Text("PREMIUM UNLOCKED")
                            .font(.caption.weight(.semibold))
                            .kerning(1.2)
                            .foregroundColor(brandOrange)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(brandOrange.opacity(0.15))
                            .clipShape(Capsule())
                        Spacer(minLength: 0)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowSeparator(.hidden)
                }

                Section("Script topic") {
                    TextField("What is your video about?", text: $topic)
                        .textInputAutocapitalization(.sentences)
                }

                Section("Audience (optional)") {
                    TextField("Who are you speaking to?", text: $audience)
                        .textInputAutocapitalization(.sentences)
                }

                Section("Tone") {
                    Picker("Tone", selection: $tone) {
                        ForEach(AITone.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Length") {
                    Picker("Length", selection: $length) {
                        ForEach(AILength.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Button(action: generateScript) {
                        HStack(spacing: 8) {
                            if isGenerating {
                                ProgressView()
                                    .progressViewStyle(.circular)
                                    .tint(.white)
                            }
                            Text("Generate Script")
                                .font(.headline)
                                .fontWeight(.bold)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(brandOrange)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isGenerating)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowSeparator(.hidden)
                }

                if !output.isEmpty {
                    Section("Your script") {
                        ScrollView {
                            Text(output)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .lineSpacing(5)
                                .textSelection(.enabled)
                                .padding(14)
                        }
                        .frame(minHeight: 180)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

                        HStack(spacing: 12) {
                            Button(action: generateScript) {
                                Label("Regenerate", systemImage: "arrow.clockwise")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .disabled(isGenerating)

                            Button(action: useScript) {
                                Label("Use This Script", systemImage: "checkmark.circle.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(brandOrange)
                            .disabled(isGenerating)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Eric · AI Script Writer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func generateScript() {
        guard !isGenerating else { return }
        isGenerating = true

        let currentTopic = topic
        let currentAudience = audience
        let currentTone = tone
        let currentLength = length

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            let script = AIScriptGenerator.generate(
                topic: currentTopic,
                tone: currentTone,
                length: currentLength,
                audience: currentAudience
            )
            self.output = script
            self.isGenerating = false
        }
    }

    private func useScript() {
        guard !output.isEmpty else { return }
        onUse(output)
        dismiss()
    }
}
