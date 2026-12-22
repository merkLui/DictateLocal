import Foundation

/// Decides whether a model's cleanup may be used: it may leave out words, for example when the speaker corrects
/// themselves, but never add, change or reorder them.
public enum CleanupGuard {
    /// Below this share of the spoken words, the model has shortened the text instead of cleaning it up.
    private static let minimumShare = 0.4
    private static let fillers: Set<String> = [
        "äh", "ähm", "ah", "öh", "ehm", "hm", "hmm", "mhm", "uh", "uhm",
        "halt", "irgendwie", "sozusagen", "quasi", "also", "ja",
    ]

    private static func words(_ text: String) -> [String] {
        // "um" is a real German word, so it only counts as a filler when set off by a comma.
        let marked = text.replacingOccurrences(of: "\\bum,", with: "uhm,", options: [.regularExpression, .caseInsensitive])
        return marked.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    /// Numbers with their sign and separators, because "-5" and "5" are the same words to `words`.
    private static func numbers(_ text: String) -> [String] {
        let pattern = "[-−+]?\\d+(?:[.,:/]\\d+)*"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    /// A number the model may have written as digits, such as "elf" for "11".
    private static func spelledOut(_ number: String) -> [String] {
        guard let value = Int(number), String(value) == number else { return [] }
        return ["de", "en"].compactMap { language in
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: language)
            formatter.numberStyle = .spellOut
            // German number words come with invisible hyphenation marks.
            return formatter.string(from: NSNumber(value: value))?.replacingOccurrences(of: "\u{AD}", with: "")
        }
    }

    public static func accepts(source: String, output: String) -> Bool {
        let original = words(source)
        let cleaned = words(output)
        guard !cleaned.isEmpty || original.isEmpty else { return false }
        let spoken = original.filter { !fillers.contains($0) }
        guard Double(cleaned.count) >= minimumShare * Double(spoken.count) else { return false }

        let spokenNumbers = numbers(source)
        let numbersAreSpoken = numbers(output).allSatisfy { number in
            spokenNumbers.contains(number) || spelledOut(number).contains(where: original.contains)
        }
        guard numbersAreSpoken else { return false }

        var rest = original[...]
        for word in cleaned {
            let spellings = [word] + spelledOut(word)
            guard let match = rest.firstIndex(where: spellings.contains) else { return false }
            rest = rest[(match + 1)...]
        }
        return true
    }
}
