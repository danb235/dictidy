import Foundation

/// A word or phrase that speech recognition keeps getting wrong, and how it should be written.
/// The user's list is applied three ways: the correct spellings are offered to Whisper as a hint,
/// dictated transcripts get an exact whole-word replacement, and every rewrite prompt includes the list.
public struct Correction: Identifiable, Codable, Equatable {
    public var id: UUID
    public var heard: String
    public var replacement: String

    public init(id: UUID = UUID(), heard: String, replacement: String) {
        self.id = id
        self.heard = heard
        self.replacement = replacement
    }

    /// Both sides are filled in, so the correction can be applied.
    public var isComplete: Bool {
        !heard.trimmingCharacters(in: .whitespaces).isEmpty
            && !replacement.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Neither side is filled in: a row that was added and never used.
    public var isBlank: Bool {
        heard.trimmingCharacters(in: .whitespaces).isEmpty
            && replacement.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

public enum Corrections {

    /// Reads a pasted list, one correction per line, such as "Scott → Scot", "VJ -> Vijay", or
    /// "Furman - > Fermin". Leading list bullets are ignored, as are lines without both sides.
    public static func parse(_ text: String) -> [Correction] {
        let separator = try! NSRegularExpression(pattern: "→|-\\s*>|=>|>")
        return text.split(whereSeparator: \.isNewline).compactMap { rawLine in
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            for bullet in ["* ", "- ", "• "] where line.hasPrefix(bullet) {
                line = String(line.dropFirst(bullet.count))
            }
            let ns = line as NSString
            guard let match = separator.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else {
                return nil
            }
            let correction = Correction(
                heard: ns.substring(to: match.range.location).trimmingCharacters(in: .whitespaces),
                replacement: ns.substring(from: NSMaxRange(match.range)).trimmingCharacters(in: .whitespaces))
            return correction.isComplete ? correction : nil
        }
    }

    /// Adds `new` to `existing`. An entry for a word already in the list replaces it in place.
    public static func merge(_ new: [Correction], into existing: [Correction]) -> [Correction] {
        var result = existing
        for correction in new {
            if let index = result.firstIndex(where: { $0.heard.lowercased() == correction.heard.lowercased() }) {
                result[index].replacement = correction.replacement
            } else {
                result.append(correction)
            }
        }
        return result
    }

    /// The corrections whose heard or written form contains `query`, ignoring case. A blank query
    /// returns the whole list.
    public static func search(_ corrections: [Correction], for query: String) -> [Correction] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return corrections }
        return corrections.filter {
            $0.heard.localizedCaseInsensitiveContains(needle)
                || $0.replacement.localizedCaseInsensitiveContains(needle)
        }
    }

    /// Rows that repeat a heard word already listed above them, ignoring case. The first entry is the
    /// one dictation applies, so only the later ones are flagged.
    public static func duplicateIDs(_ corrections: [Correction]) -> Set<UUID> {
        var seen = Set<String>()
        var duplicates = Set<UUID>()
        for correction in corrections {
            let key = correction.heard.trimmingCharacters(in: .whitespaces).lowercased()
            guard !key.isEmpty else { continue }
            if !seen.insert(key).inserted { duplicates.insert(correction.id) }
        }
        return duplicates
    }

    /// The list without rows that were added and left empty.
    public static func withoutBlankRows(_ corrections: [Correction]) -> [Correction] {
        corrections.filter { !$0.isBlank }
    }

    /// What importing pasted text would do, shown before the user confirms.
    public struct ImportSummary: Equatable {
        /// Lines read as a correction.
        public var recognized: Int
        /// Of those, how many replace a word already in the list.
        public var updating: Int
        /// Lines with text that could not be read as a correction.
        public var skipped: Int

        public init(recognized: Int, updating: Int, skipped: Int) {
            self.recognized = recognized
            self.updating = updating
            self.skipped = skipped
        }

        public var description: String {
            guard recognized > 0 || skipped > 0 else { return "Nothing pasted yet." }
            var parts = [recognized == 1 ? "1 correction recognized" : "\(recognized) corrections recognized"]
            if updating > 0 {
                parts.append(updating == 1 ? "1 updates a word already in your list"
                                           : "\(updating) update words already in your list")
            }
            if skipped > 0 {
                parts.append(skipped == 1 ? "1 line skipped (no arrow, or one side empty)"
                                          : "\(skipped) lines skipped (no arrow, or one side empty)")
            }
            return parts.joined(separator: ". ") + "."
        }
    }

    public static func importSummary(_ text: String, into existing: [Correction]) -> ImportSummary {
        let parsed = parse(text)
        let lines = text.split(whereSeparator: \.isNewline)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        let known = Set(existing.map { $0.heard.lowercased() })
        return ImportSummary(recognized: parsed.count,
                             updating: parsed.filter { known.contains($0.heard.lowercased()) }.count,
                             skipped: lines - parsed.count)
    }

    /// Replaces each heard word or phrase, as a whole word and ignoring case, with its correction.
    /// Used on dictated transcripts only. Typed text is left to the rewrite prompt.
    public static func apply(_ corrections: [Correction], to text: String) -> String {
        corrections.filter(\.isComplete).reduce(text) { text, correction in
            let heard = NSRegularExpression.escapedPattern(for: correction.heard.trimmingCharacters(in: .whitespaces))
            let pattern = "(?<![\\p{L}\\p{N}])" + heard + "(?![\\p{L}\\p{N}])"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return text }
            let template = NSRegularExpression.escapedTemplate(
                for: correction.replacement.trimmingCharacters(in: .whitespaces))
            return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text),
                                                  withTemplate: template)
        }
    }

    /// The correct spellings as a Whisper hint, which nudges recognition toward them.
    public static func whisperHint(_ corrections: [Correction]) -> String? {
        var seen = Set<String>()
        let words = corrections.filter(\.isComplete)
            .map { $0.replacement.trimmingCharacters(in: .whitespaces) }
            .filter { seen.insert($0.lowercased()).inserted }
        return words.isEmpty ? nil : "Glossary: " + words.joined(separator: ", ") + "."
    }

    /// The list as a section of the rewrite system prompt.
    public static func promptSection(_ corrections: [Correction]) -> String? {
        let lines = corrections.filter(\.isComplete).map {
            "- \($0.heard.trimmingCharacters(in: .whitespaces)) → \($0.replacement.trimmingCharacters(in: .whitespaces))"
        }
        guard !lines.isEmpty else { return nil }
        return "Apply these corrections. Wherever the text contains the word or phrase on the left, "
            + "write the one on the right instead:\n" + lines.joined(separator: "\n")
    }
}
