import Foundation

/// Turns away slurs, explicit sexual words and threats wherever people type. Everyday swearing between friends is fine.
enum Words {
    // Stored in ROT13 so the words themselves aren't spelled out in the code.
    private static let words = Set(rot13("""
avttre avttn snttbg snt genaal xvxr fcvp puvax tbbx jrgonpx enturnq gbjryurnq cnxv orare pbba qlxr ergneq gneq
phag juber fyhg phzfubg oybjwbo unaqwbo evzwbo qvyqb tnatonat perneccvr qrrcguebng cbea cbeab uragnv
encr encvfg zbyrfg cnrqb crqb crqbcuvyr cnrqbcuvyr xlf anmv puvyqcbea
""").split(whereSeparator: \.isWhitespace).map(String.init))
    private static let phrases = [
        "xvyy lbhefrys", "xvyy lbhe frys", "unat lbhefrys", "tb qvr", "unvy uvgyre", "uvgyre jnf evtug", "juvgr cbjre",
        "v jvyy xvyy lbh", "v zn xvyy lbh", "vz tbaan xvyy lbh", "v jvyy encr lbh", "fhpx zl qvpx", "fhpx zl pbpx", "puvyq cbea"
    ].map(rot13)
    private static let swaps: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i"]

    static func rot13(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { c in
            guard (97...122).contains(c.value) else { return c }
            return Unicode.Scalar((c.value - 97 + 13) % 26 + 97)!
        }))
    }

    private static let habits = Set(["cbea", "cbeab"].map(rot13))  // fine to name in a promise to stop

    static func objectionable(_ text: String, quitting: Bool = false) -> Bool {
        let plain = String(String.UnicodeScalarView(text.lowercased().decomposedStringWithCompatibilityMapping.unicodeScalars
            .filter { $0.properties.canonicalCombiningClass == .notReordered }))
        for version in [plain, String(plain.map { swaps[$0] ?? $0 })] {
            let tokens = letters(joinSpaced(version.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")))
            for token in tokens {
                for t in [token, squeeze(token, to: 1), squeeze(token, to: 2)] where known(t) && !(quitting && habits.contains(t)) { return true }  // stretched letters
            }
            let joined = " \(tokens.joined(separator: " ")) "
            if phrases.contains(where: { joined.contains(" \($0) ") }) { return true }
        }
        return false
    }

    private static func known(_ word: String) -> Bool {
        words.contains(word) || (word.hasSuffix("s") && words.contains(String(word.dropLast())))
            || (word.hasSuffix("es") && words.contains(String(word.dropLast(2))))
    }

    private static func letters(_ text: String) -> [String] {
        text.split { !("a"..."z").contains($0) || !$0.isASCII }.map(String.init)
    }

    /// "s p a c e d" and "d.o.t.t.e.d" back into one word.
    private static func joinSpaced(_ text: String) -> String {
        guard let pattern = try? NSRegularExpression(pattern: #"\b(?:[a-z][\s.*_-]+){2,}[a-z]\b"#) else { return text }
        var out = text
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: text) else { continue }
            out.replaceSubrange(range, with: letters(String(text[range])).joined())
        }
        return out
    }

    private static func squeeze(_ word: String, to count: Int) -> String {
        word.replacingOccurrences(of: #"(.)\1{2,}"#, with: count == 1 ? "$1" : "$1$1", options: .regularExpression)
    }
}
