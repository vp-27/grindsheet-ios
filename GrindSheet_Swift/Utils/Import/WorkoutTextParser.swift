import Foundation

/// One line of pasted workout text, interpreted but not yet matched to a real exercise.
struct ParsedWorkoutLine: Equatable {
    var rawLine: String
    /// The exercise exactly as written ("bb bench", "OHP").
    var exerciseText: String
    /// Heaviest/only weight found, in `unit` (or the user's unit when `unit` is nil).
    var weight: Double?
    /// Unit written next to the number, if any ("30kg", "225 lbs").
    var unit: WeightUnit?
    var sets: Int?
    var reps: Int?
    /// For lines listing several sets ("135x10, 185x5"), the sets spelled out.
    var setsDetail: String?
    var note: String?
}

/// Turns free-form workout notes into structured lines. Pure and deterministic so it can be
/// unit-tested; matching to the exercise library happens separately in `ExerciseMatcher`.
///
/// Understands, per line (one exercise per line):
///   "Bench Press 185x5"            weight × reps
///   "Squat 225 3x5" / "Squat 3x5 @ 225"   sets × reps with a separate weight
///   "Bench 135x10, 185x5, 205x3"   several sets (top set becomes the weight)
///   "Curl 30kg x 10", "Deadlift 315 lbs"   explicit units
///   "OHP 95 3 sets of 8"           "sets of" phrasing
///   "- Row 150x8 (felt heavy)"     bullets/numbering are stripped, parentheses become the note
///   "bench for thirty", "leg press 50 for five", "bench for 30 and squat for 50"   spoken phrasing
///                                  (see `WorkoutLanguage`)
enum WorkoutTextParser {
    
    /// Reads free text into one line per exercise. Spoken phrasing ("bench for thirty and leg
    /// press fifty for five") is normalized first by `WorkoutLanguage`.
    static func parse(_ text: String) -> [ParsedWorkoutLine] {
        WorkoutLanguage.lines(from: text).compactMap { parseLine($0) }
    }
    
    static func parseLine(_ raw: String) -> ParsedWorkoutLine? {
        var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }
        
        // Bullets and list numbering: "- ", "• ", "* ", "1. ", "2) "
        line = line.replacingOccurrences(of: #"^\s*(?:[-•*–—]+|\d+[.)])\s+"#, with: "", options: .regularExpression)
        guard !line.isEmpty else { return nil }
        
        // Parenthetical remarks become the note
        var note: String?
        if let range = line.range(of: #"\(([^)]*)\)"#, options: .regularExpression) {
            let inner = String(line[range]).trimmingCharacters(in: CharacterSet(charactersIn: "() "))
            note = inner.isEmpty ? nil : inner
            line.removeSubrange(range)
            line = line.trimmingCharacters(in: .whitespaces)
        }
        
        // Split "name" from the numeric part at the first number that isn't glued to a letter
        var exerciseText: String
        var rest: String
        if let digit = line.range(of: #"(?<![A-Za-z0-9])\d"#, options: .regularExpression) {
            exerciseText = String(line[..<digit.lowerBound])
            rest = String(line[digit.lowerBound...])
        } else {
            exerciseText = line
            rest = ""
        }
        exerciseText = exerciseText.trimmingCharacters(in: CharacterSet(charactersIn: " :-–—@xX×,+").union(.whitespaces))
        
        // "3x5 Squat 225": nothing before the first number, so pull the words out of the rest
        if exerciseText.isEmpty {
            let words = rest.replacingOccurrences(
                of: #"(?i)[\d.]+|\b(?:lbs?|pounds?|kgs?|kilograms?|kilos?|sets?|reps?|of|for|at)\b|[x×@*,]"#,
                with: " ", options: .regularExpression
            )
            exerciseText = words.split(separator: " ").joined(separator: " ")
        }
        
        var parsed = ParsedWorkoutLine(rawLine: raw.trimmingCharacters(in: .whitespacesAndNewlines),
                                       exerciseText: exerciseText, note: note)
        guard !rest.isEmpty else { return parsed }   // a heading or an exercise with no numbers
        
        // Unit written next to a number
        if let unitMatch = firstMatch(#"(?i)\d\s*(lbs?|pounds?|kgs?|kilograms?|kilos?)\b"#, in: rest, group: 1) {
            parsed.unit = unitMatch.lowercased().hasPrefix("k") ? .kg : .lbs
        }
        rest = rest.replacingOccurrences(of: #"(?i)(?<![a-z])(?:lbs?|pounds?|kgs?|kilograms?|kilos?)\b"#, with: " ", options: .regularExpression)
        
        // "3 sets of 8", "3 sets x 8"
        var explicitSets: Int?
        var explicitReps: Int?
        if let m = captures(#"(?i)(\d+)\s*sets?\s*(?:of|x|×)?\s*(\d+)"#, in: rest).first {
            explicitSets = Int(m[0]); explicitReps = Int(m[1])
            rest = rest.replacingOccurrences(of: #"(?i)(\d+)\s*sets?\s*(?:of|x|×)?\s*(\d+)"#, with: " ", options: .regularExpression)
        } else if let m = captures(#"(?i)(\d+)\s*reps?\b"#, in: rest).first {
            explicitReps = Int(m[0])
            rest = rest.replacingOccurrences(of: #"(?i)(\d+)\s*reps?\b"#, with: " ", options: .regularExpression)
        }
        
        // "A x B x C": weight × reps × sets ("315x5x3") or sets × reps × weight ("3x5x315").
        // The heaviest number is the weight; the middle one is always the reps.
        let triplePattern = #"(\d+(?:\.\d+)?)\s*[x×*]\s*(\d+(?:\.\d+)?)\s*[x×*]\s*(\d+(?:\.\d+)?)"#
        var tripleWeight: Double?
        if let t = captures(triplePattern, in: rest).first, t.count == 3,
           let a = Double(t[0]), let b = Double(t[1]), let c = Double(t[2]) {
            if a >= c {
                tripleWeight = a; parsed.reps = Int(b); parsed.sets = Int(c)
            } else {
                tripleWeight = c; parsed.reps = Int(b); parsed.sets = Int(a)
            }
            rest = rest.replacingOccurrences(of: triplePattern, with: " ", options: .regularExpression)
        }
        
        // "A x B" pairs
        let pairPattern = #"(\d+(?:\.\d+)?)\s*[x×*]\s*(\d+(?:\.\d+)?)"#
        let pairs = captures(pairPattern, in: rest).compactMap { m -> (Double, Double)? in
            guard let a = Double(m[0]), let b = Double(m[1]) else { return nil }
            return (a, b)
        }
        let restWithoutPairs = rest.replacingOccurrences(of: pairPattern, with: " ", options: .regularExpression)
        let standalone = captures(#"(\d+(?:\.\d+)?)"#, in: restWithoutPairs).compactMap { Double($0[0]) }
        
        if let tripleWeight {
            parsed.weight = tripleWeight
        } else if !pairs.isEmpty, let loose = standalone.first {
            // "3x5 @ 225" / "225 3x5": the pair is sets × reps, the loose number is the weight
            parsed.weight = loose
            parsed.sets = Int(pairs[0].0)
            parsed.reps = Int(pairs[0].1)
        } else if pairs.count == 1 {
            // "185x5": weight × reps
            parsed.weight = pairs[0].0
            parsed.reps = Int(pairs[0].1)
        } else if pairs.count > 1 {
            // "135x10, 185x5, 205x3": several sets; the heaviest is the headline weight
            let top = pairs.max { $0.0 < $1.0 }!
            parsed.weight = top.0
            parsed.reps = Int(top.1)
            parsed.sets = pairs.count
            parsed.setsDetail = pairs.map { "\(format($0.0))×\(format($0.1))" }.joined(separator: ", ")
        } else if let first = standalone.first {
            parsed.weight = first
            if explicitReps == nil, standalone.count >= 2 { explicitReps = Int(standalone[1]) }   // "Squat 225 5"
        }
        
        if let explicitSets { parsed.sets = explicitSets }
        if let explicitReps { parsed.reps = explicitReps }
        
        // Reject numbers that can't be a weight (years, rep counts mistaken for weight, etc.)
        if let weight = parsed.weight, weight <= 0 || weight > 2000 { parsed.weight = nil }
        return parsed
    }
    
    // MARK: - Regex helpers
    
    private static func format(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(value)
    }
    
    /// All matches' capture groups (group 1…n) as strings.
    private static func captures(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).map { match in
            (1..<match.numberOfRanges).compactMap { index in
                Range(match.range(at: index), in: text).map { String(text[$0]) }
            }
        }
    }
    
    private static func firstMatch(_ pattern: String, in text: String, group: Int) -> String? {
        captures(pattern, in: text).first.flatMap { $0.indices.contains(group - 1) ? $0[group - 1] : nil }
    }
}
