import Foundation

/// A candidate exercise for a piece of free text, with a 0…1 score.
struct ExerciseMatch: Identifiable, Equatable {
    let exercise: Exercise
    let score: Double
    var id: UUID { exercise.id }
    
    enum Confidence { case high, medium, low }
    
    var confidence: Confidence {
        if score >= 0.85 { return .high }
        if score >= 0.6 { return .medium }
        return .low
    }
}

/// Fuzzy-matches what someone wrote ("bb bench", "OHP", "pullups") to exercises in the library.
/// Pure and deterministic. Never decides silently: low/medium results are surfaced for review.
enum ExerciseMatcher {
    
    /// Best match first. `isAmbiguous` is true when the top two are nearly tied
    /// (e.g. "bench press" with both a barbell and a dumbbell version).
    static func rank(_ query: String, in exercises: [Exercise], limit: Int = 4) -> (matches: [ExerciseMatch], isAmbiguous: Bool) {
        let queryTokens = tokens(query)
        guard !queryTokens.isEmpty else { return ([], false) }
        
        let scored = exercises
            .map { ExerciseMatch(exercise: $0, score: score(queryTokens, tokens($0.name))) }
            .filter { $0.score > 0.3 }
            .sorted { $0.score > $1.score }
        
        let top = Array(scored.prefix(limit))
        let ambiguous = top.count > 1 && top[0].score < 1.0 && (top[0].score - top[1].score) < 0.03
        return (top, ambiguous)
    }
    
    // MARK: - Scoring
    
    static func score(_ query: [String], _ candidate: [String]) -> Double {
        let q = Set(query), c = Set(candidate)
        guard !q.isEmpty, !c.isEmpty else { return 0 }
        if q == c { return 1.0 }
        
        let intersection = Double(q.intersection(c).count)
        let jaccard = intersection / Double(q.union(c).count)
        let spelling = similarity(query.joined(separator: " "), candidate.joined(separator: " "))
        var value = max(jaccard, spelling * 0.95)
        
        // Everything written is part of the exercise name (or vice versa): a strong signal
        if q.isSubset(of: c) || c.isSubset(of: q) {
            value = max(value, 0.7 + 0.25 * jaccard)
        }
        return min(value, 0.99)   // only an exact token match may reach 1.0
    }
    
    // MARK: - Normalisation
    
    private static let aliases: [String: [String]] = [
        "bb": ["barbell"], "db": ["dumbbell"], "dbs": ["dumbbell"], "kb": ["kettlebell"],
        "ohp": ["overhead", "press"], "rdl": ["romanian", "deadlift"], "dl": ["deadlift"],
        "bp": ["bench", "press"], "sq": ["squat"], "mil": ["military"],
        "pullup": ["pull", "up"], "pullups": ["pull", "up"], "chinup": ["chin", "up"], "chinups": ["chin", "up"],
        "pushup": ["push", "up"], "pushups": ["push", "up"], "situp": ["sit", "up"], "situps": ["sit", "up"],
        "pulldown": ["pull", "down"], "pulldowns": ["pull", "down"], "pushdown": ["push", "down"],
        "tri": ["tricep"], "bi": ["bicep"], "incl": ["incline"], "decl": ["decline"],
        "skullcrusher": ["skull", "crusher"], "skullcrushers": ["skull", "crusher"],
        "dips": ["dip"], "lats": ["lat"], "delts": ["delt"], "quads": ["quad"], "abs": ["ab"]
    ]
    
    private static let stopWords: Set<String> = ["the", "a", "an", "of", "with", "and", "on"]
    
    static func tokens(_ text: String) -> [String] {
        let cleaned = text.lowercased().unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(cleaned)
            .split(separator: " ")
            .map(String.init)
            .flatMap { aliases[$0] ?? [$0] }
            .filter { !stopWords.contains($0) }
            .map { singular($0) }
    }
    
    private static func singular(_ word: String) -> String {
        guard word.count > 2, word.hasSuffix("s"), !word.hasSuffix("ss") else { return word }
        return String(word.dropLast())
    }
    
    // MARK: - Spelling similarity (Levenshtein ratio)
    
    private static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(a), y = Array(b)
        let longest = max(x.count, y.count)
        guard longest > 0 else { return 1 }
        return 1 - Double(editDistance(x, y)) / Double(longest)
    }
    
    private static func editDistance(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        for (i, ca) in a.enumerated() {
            var current = [i + 1]
            for (j, cb) in b.enumerated() {
                current.append(min(previous[j + 1] + 1, current[j] + 1, previous[j] + (ca == cb ? 0 : 1)))
            }
            previous = current
        }
        return previous[b.count]
    }
}
