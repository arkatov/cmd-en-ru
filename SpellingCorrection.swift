import Foundation

// Local dictionary suggestions only. Complete words are required: correcting
// «понад» mid-keystroke would corrupt «понадобится».
enum SpellingCorrection {
    static let prepositions = ["изза": "из-за", "изпод": "из-под", "понад": "по-над"]
    static func cost(_ source: String, _ target: String) -> Int {
        let a = Array(source), b = Array(target)
        guard a.count <= 40, b.count <= 40 else { return Int.max }
        let confusions: [Set<Character>] = [Set("ао"), Set("еи"), Set("иы"), Set("еэ"), Set("её"), Set("ая"), Set("ую")]
        var rows = (0...a.count).map { i in (0...b.count).map { j in i == 0 ? j * 2 : (j == 0 ? i * 2 : 0) } }
        for i in 1..<(a.count + 1) {
            for j in 1..<(b.count + 1) {
                let change = a[i - 1] == b[j - 1] ? 0 : (confusions.contains { $0.contains(a[i - 1]) && $0.contains(b[j - 1]) } ? 1 : 2)
                rows[i][j] = min(rows[i - 1][j] + 2, rows[i][j - 1] + 2, rows[i - 1][j - 1] + change)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    rows[i][j] = min(rows[i][j], rows[i - 2][j - 2] + 2)
                }
            }
        }
        return rows[a.count][b.count]
    }
    static func candidate(_ token: String, completed: Bool, known: (String) -> Bool,
                          guesses: (String) -> [String], preferred: (String) -> String?) -> String? {
        guard completed, token.count <= 48 else { return nil }
        let punctuation = Set<Character>(".,!?;:…")
        let suffix = String(token.reversed().prefix { punctuation.contains($0) }.reversed())
        let word = String(token.dropLast(suffix.count)), lower = word.lowercased()
        guard (3...40).contains(word.count), word != word.uppercased(),
              word.dropFirst().allSatisfy({ !$0.isUppercase }),
              lower.unicodeScalars.allSatisfy({ (0x430...0x44f).contains($0.value) || $0.value == 0x451 }) else { return nil }
        func preserveCase(_ replacement: String) -> String {
            (word.first?.isUppercase == true ? replacement.prefix(1).uppercased() + replacement.dropFirst() : replacement) + suffix
        }
        if let replacement = prepositions[lower] { return preserveCase(replacement) }
        guard !known(lower) else { return nil }
        // Productive affectionate forms are not necessarily dictionary entries.
        // Preserve them when their noun stem is known instead of changing meaning.
        for suffix in ["ейка", "ейки", "ейку", "ейке", "ейкой", "ик", "ика", "ику", "иком", "ике", "ики", "иков"] where lower.hasSuffix(suffix) {
            let stem = String(lower.dropLast(suffix.count))
            if stem.count >= 3, known(stem) || known(stem + "ь") { return nil }
        }
        let automatic = preferred(lower)
        var suggestions = Array(guesses(lower).prefix(16))
        if let automatic { suggestions.append(automatic) }
        let ranked = Set(suggestions).compactMap { suggestion -> (String, Int)? in
            guard suggestion != lower, suggestion == suggestion.lowercased(),
                  suggestion.unicodeScalars.allSatisfy({ (0x430...0x44f).contains($0.value) || $0.value == 0x451 }), known(suggestion) else { return nil }
            let distance = cost(lower, suggestion)
            return distance <= 2 ? (suggestion, distance) : nil
        }
        guard let minimum = ranked.map({ $0.1 }).min() else { return nil }
        let best = ranked.filter { $0.1 == minimum }.map { $0.0 }
        if best.count == 1 { return preserveCase(best[0]) }
        if let automatic, best.contains(automatic) { return preserveCase(automatic) }
        return nil // Ambiguous guesses must not become arbitrary replacements.
    }
}
