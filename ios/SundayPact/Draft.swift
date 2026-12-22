import Foundation
import Security

/// What someone has written while getting started. Saved on the phone until the server has it.
struct Draft: Codable, Equatable {
    enum Step: String, Codable { case welcome, link, resolution, promise, group, join, sending, share, remind }

    struct Goal: Codable, Equatable { var text, weekly: String }

    static let most = 3  // the same as MAX_GOALS in server/app.py
    var step = Step.welcome
    var others: [Goal] = []  // finished ones; `resolution` and `weekly` are the one being written
    var resolution = ""
    var weekly = ""
    var suggested = ""  // the last promise we suggested, so we only replace our own words
    var name = ""
    var group = ""
    var stake = ""
    var first = Day.upcomingSundays()[0]
    var invite: String? { didSet { if invite != oldValue { key = Draft.newKey() } } }  // the code from an invite link
    var key = Draft.newKey()  // becomes the sign-in token, so a retry can't create a second account

    var written: Bool { !resolution.trimmed.isEmpty && !weekly.trimmed.isEmpty }

    var goals: [Goal] { others + [Goal(text: resolution.trimmed, weekly: weekly.trimmed)] }
    var repeats: Bool { others.contains { $0.text.lowercased() == resolution.trimmed.lowercased() } }

    /// Puts the current resolution with the finished ones and starts a new one.
    mutating func addAnother() {
        others = goals
        (resolution, weekly, suggested, step) = ("", "", "", .resolution)
    }

    /// Goes back to the last finished one, without the one being written.
    mutating func skipThis() {
        guard let last = others.popLast() else { return }
        (resolution, weekly, suggested, step) = (last.text, last.weekly, "", .promise)
    }

    mutating func suggest() {
        let idea = Draft.suggestion(for: resolution)
        if weekly.trimmed.isEmpty || weekly == suggested { weekly = idea }
        suggested = idea
    }

    /// The same ideas as SHAPES in server/app.py.
    static func suggestion(for text: String) -> String {
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        if has(#"\b(stop|quit|less|no more|cut|avoid)\b"#) { return "Swap it for something else 3 times" }
        if has(#"\b(every|daily|week|weekly|times|each|more)\b"#) { return "Do it 3 times" }
        if has(#"\d|\bsave\b"#) { return "Move it forward once and log it" }
        if has(#"\b(finish|launch|build|write|make|learn|start|create)\b"#) { return "One hour on the next step" }
        return "Do it 3 times"
    }

    private static func newKey() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { fatalError("No secure random numbers") }
        return Data(bytes).base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    // Saving

    private static let place = "draft"

    static func load() -> Draft {
        #if DEBUG  // lets screenshots open one step: -onboardingStep <step> [-onboardingInvite <code>]
        if let raw = UserDefaults.standard.string(forKey: "onboardingStep"), let step = Step(rawValue: raw) {
            var sample = Draft()
            sample.step = step
            if step != .share && step != .remind { sample.resolution = "Run every week" }
            if step != .resolution { sample.suggest() }
            sample.invite = UserDefaults.standard.string(forKey: "onboardingInvite")
            return sample
        }
        #endif
        guard let data = UserDefaults.standard.data(forKey: place), var draft = try? JSONDecoder().decode(Draft.self, from: data) else { return Draft() }
        if !Day.upcomingSundays().contains(draft.first) { draft.first = Day.upcomingSundays()[0] }  // written a while ago
        return draft
    }

    func save() {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "onboardingStep") != nil { return }
        #endif
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Draft.place)
    }
}
