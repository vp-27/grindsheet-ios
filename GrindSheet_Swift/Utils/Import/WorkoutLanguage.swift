import Foundation

/// Turns spoken-style workout text into the compact form `WorkoutTextParser` understands, so
/// "bench for thirty and leg press fifty for five" reads like "bench 30" / "leg press 50 x 5".
///
/// It handles:
///   written numbers      "thirty", "forty-five", "one hundred and ten", "one thirty five" (135)
///   "for" phrases        "50 for 5" (weight for reps), "for 30" (weight), "for 5 reps" (reps)
///   "by"                 "three by five" -> "3x5"
///   several exercises    "bench for 30 and leg press for 50" -> two lines
///   filler               "I did bench at 185 for 5 reps"
///
/// Number words are only converted when context says they're quantities, so exercise names such as
/// "one arm dumbbell row" are left alone.
enum WorkoutLanguage {
    
    /// One normalized line per exercise, from free text (lines, "and", "then", ";").
    static func lines(from text: String) -> [String] {
        var result: [String] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = normalize(String(raw))
            guard !line.isEmpty else { continue }
            result.append(contentsOf: clauses(in: line))
        }
        return result
    }
    
    // MARK: - Normalizing one line
    
    static func normalize(_ line: String) -> String {
        var s = line.trimmingCharacters(in: .whitespacesAndNewlines)
        s = convertNumberWords(in: s)
        
        // Leading filler: "I did", "just logged", "add"
        s = replace(#"(?i)^\s*(?:i\s+)?(?:just\s+|also\s+)?(?:did|do|done|log|logged|add|added|lifted|hit|got|finished)\s+"#, in: s, with: "")
        // "five by five" -> "5x5"
        s = replace(#"(?i)(\d+(?:\.\d+)?)\s+by\s+(\d+(?:\.\d+)?)"#, in: s, with: "$1x$2")
        // "for 5 reps", "for 3 sets", "for 5 times" -> "5 reps"
        s = replace(#"(?i)\bfor\s+(\d+)\s*(reps?|times|sets?)\b"#, in: s, with: "$1 $2")
        // "50 for 5" / "50 lbs for 5": weight for reps -> "50 x 5"
        s = replace(#"(?i)(\d+(?:\.\d+)?)(\s*(?:lbs?|pounds?|kgs?|kilograms?|kilos?))?\s+for\s+(\d+)\b"#, in: s, with: "$1$2 x $3")
        // What's left of "for 30", "at 135", "@ 135" is just the number
        s = replace(#"(?i)\b(?:for|at)\s+(?=\d)|@\s*(?=\d)"#, in: s, with: "")
        s = replace(#"(?i)\b(?:times|each)\b"#, in: s, with: "")
        s = replace(#"\s{2,}"#, in: s, with: " ")
        return s.trimmingCharacters(in: .whitespaces)
    }
    
    // MARK: - Splitting a sentence into exercises
    
    /// Splits on "and" / "then" / ";" outside parentheses. A piece with no exercise words
    /// ("185x3" in "bench 135x5 and 185x3") is more sets of the previous exercise, not a new one.
    private static func clauses(in line: String) -> [String] {
        guard let delimiter = try? NSRegularExpression(pattern: #"(?i)\s+(?:and|then)\s+|\s*;\s*|\s+\+\s+"#),
              let parens = try? NSRegularExpression(pattern: #"\([^)]*\)"#) else { return [line] }
        
        let whole = NSRange(line.startIndex..., in: line)
        let protected = parens.matches(in: line, range: whole).map(\.range)
        let breaks = delimiter.matches(in: line, range: whole).map(\.range).filter { match in
            !protected.contains { NSIntersectionRange($0, match).length > 0 }
        }
        guard !breaks.isEmpty else { return [line] }
        
        var pieces: [String] = []
        var cursor = line.startIndex
        for range in breaks {
            guard let r = Range(range, in: line) else { continue }
            pieces.append(String(line[cursor..<r.lowerBound]))
            cursor = r.upperBound
        }
        pieces.append(String(line[cursor...]))
        
        var result: [String] = []
        for piece in pieces.map({ $0.trimmingCharacters(in: .whitespaces) }) where !piece.isEmpty {
            if !result.isEmpty, !hasExerciseWords(piece) {
                result[result.count - 1] += ", " + piece
            } else {
                result.append(piece)
            }
        }
        return result.isEmpty ? [line] : result
    }
    
    /// Whether anything in the text reads like an exercise name rather than just numbers and units.
    private static func hasExerciseWords(_ text: String) -> Bool {
        var s = replace(#"\([^)]*\)"#, in: text, with: " ")
        s = replace(#"(?i)(?<=\d)\s*[x×]\s*(?=\d)"#, in: s, with: " ")     // the x in "185x3" is a multiplier
        s = replace(#"(?i)\b(?:lbs?|pounds?|kgs?|kilograms?|kilos?|sets?|reps?|times|of|for|at|by|x)\b|[\d.×@*,]"#, in: s, with: " ")
        return s.contains { $0.isLetter }
    }
    
    // MARK: - Written numbers
    
    private static let units: [String: Int] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8,
        "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15,
        "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19
    ]
    private static let tens: [String: Int] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fourty": 40, "fifty": 50,
        "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90
    ]
    
    private static func isNumberWord(_ word: String) -> Bool {
        units[word] != nil || tens[word] != nil || word == "hundred"
    }
    
    /// Words that, right before or after a number word, say it's a quantity.
    private static let markersBefore: Set<String> = ["for", "at", "@", "x", "×", "by", "of"]
    private static let markersAfter: Set<String> = [
        "for", "x", "×", "by", "and", "then", "set", "sets", "rep", "reps", "time", "times",
        "lb", "lbs", "pound", "pounds", "kg", "kgs", "kilo", "kilos", "kilogram", "kilograms"
    ]
    
    private struct Token {
        var core: String          // the word without trailing punctuation
        var trailing: String      // punctuation that followed it
        var lower: String { core.lowercased() }
    }
    
    private static func convertNumberWords(in line: String) -> String {
        // Split into words, expanding "forty-five" into two number words
        var tokens: [Token] = []
        for piece in line.split(separator: " ", omittingEmptySubsequences: true) {
            var text = String(piece)
            var trailing = ""
            while let last = text.last, ",.;:!?".contains(last) {
                trailing = String(last) + trailing
                text.removeLast()
            }
            let parts = text.split(separator: "-").map(String.init)
            if parts.count > 1, parts.allSatisfy({ isNumberWord($0.lowercased()) }) {
                for (index, part) in parts.enumerated() {
                    tokens.append(Token(core: part, trailing: index == parts.count - 1 ? trailing : ""))
                }
            } else {
                tokens.append(Token(core: text, trailing: trailing))
            }
        }
        
        let words = tokens.map(\.lower)
        var output: [String] = []
        var i = 0
        while i < tokens.count {
            let startsNumber = isNumberWord(words[i]) || (words[i] == "a" && i + 1 < words.count && words[i + 1] == "hundred")
            guard startsNumber, let chunk = chunk(words, at: i) else {
                output.append(tokens[i].core + tokens[i].trailing)
                i += 1
                continue
            }
            
            let end = i + chunk.length
            let previous = i > 0 ? words[i - 1] : nil
            let next = end < words.count ? words[end] : nil
            let isQuantity = chunk.length > 1
                || end == words.count
                || previous.map { markersBefore.contains($0) || $0.first?.isNumber == true } == true
                || next.map { markersAfter.contains($0) || $0.first?.isNumber == true } == true
            
            if isQuantity {
                output.append(String(chunk.value) + tokens[end - 1].trailing)
            } else {
                for k in i..<end { output.append(tokens[k].core + tokens[k].trailing) }
            }
            i = end
        }
        return output.joined(separator: " ")
    }
    
    /// Reads one number starting at `start`: "forty five", "one hundred and five", "two twenty five".
    private static func chunk(_ w: [String], at start: Int) -> (value: Int, length: Int)? {
        var i = start
        var value: Int
        
        if w[i] == "a", i + 1 < w.count, w[i + 1] == "hundred" {
            value = 1; i += 1                                   // "a hundred"
        } else if let unit = units[w[i]] {
            value = unit; i += 1
        } else if let ten = tens[w[i]] {
            value = ten; i += 1
            if i < w.count, let unit = units[w[i]], (1...9).contains(unit) { value += unit; i += 1 }
            return (value, i - start)                            // "forty five"
        } else {
            return nil
        }
        
        if i < w.count, w[i] == "hundred" {                      // "one hundred (and) ten"
            var total = value * 100
            i += 1
            var j = i
            if j + 1 < w.count, w[j] == "and", units[w[j + 1]] != nil || tens[w[j + 1]] != nil { j += 1 }
            if j < w.count, let ten = tens[w[j]] {
                total += ten; j += 1
                if j < w.count, let unit = units[w[j]], (1...9).contains(unit) { total += unit; j += 1 }
                return (total, j - start)
            } else if j < w.count, let unit = units[w[j]], unit > 0 {
                return (total + unit, j + 1 - start)
            }
            return (total, i - start)
        }
        
        if (1...9).contains(value), i < w.count {                // gym speak: "one thirty five" = 135
            if let ten = tens[w[i]] {
                var total = value * 100 + ten
                var j = i + 1
                if j < w.count, let unit = units[w[j]], (1...9).contains(unit) { total += unit; j += 1 }
                return (total, j - start)
            }
            if let teen = units[w[i]], (10...19).contains(teen) { // "three fifteen" = 315
                return (value * 100 + teen, i + 1 - start)
            }
        }
        return (value, i - start)
    }
    
    // MARK: - Regex helper
    
    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
    }
}
