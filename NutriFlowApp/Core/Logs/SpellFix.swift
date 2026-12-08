import UIKit

/// A search with a typo in it ("bananna", "chiken breast") becomes what was meant, word by
/// word, with the phone's own English dictionary. Nil when nothing looks misspelled.
enum SpellFix {
    @MainActor static func corrected(_ text: String) -> String? {
        let checker = UITextChecker()
        let words = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        var changed = false
        let fixed = words.map { word -> String in
            // Numbers, short words and brand-like capitals are left alone.
            guard word.count >= 3, word.allSatisfy(\.isLetter) else { return word }
            let range = NSRange(location: 0, length: (word as NSString).length)
            let miss = checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false, language: "en_US")
            guard miss.location != NSNotFound,
                  let guess = checker.guesses(forWordRange: miss, in: word, language: "en_US")?.first
            else { return word }
            changed = true
            return word.first?.isUppercase == true ? guess.capitalized : guess.lowercased()
        }
        return changed ? fixed.joined(separator: " ") : nil
    }
}
