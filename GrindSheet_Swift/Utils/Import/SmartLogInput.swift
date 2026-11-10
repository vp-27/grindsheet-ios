import Foundation

/// What the Log Workout box should do with what was typed or pasted.
///
/// One box covers two jobs: plain words search the exercise list, and anything with numbers in it
/// ("Bench 185x5", or a pasted multi-line workout) is read as a workout to log.
enum SmartLogInput: Equatable {
    case empty
    /// Just words: filter the exercise list.
    case search(String)
    /// Looks like logged numbers: one line with a weight, or several lines.
    case workout(String)
    
    static func classify(_ text: String) -> SmartLogInput {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        
        // Several lines is a pasted list
        let rawLines = trimmed.split(whereSeparator: \.isNewline).filter { !$0.allSatisfy(\.isWhitespace) }
        if rawLines.count > 1 { return .workout(trimmed) }
        
        // One line: it's a workout if any exercise in it has a weight beside it, including spoken
        // forms and several exercises in a sentence. ("incline press" is a search, "incline press
        // 135" or "incline press for one thirty five" is a log, and "curl and press" is still a search.)
        let isWorkout = WorkoutTextParser.parse(trimmed).contains {
            $0.weight != nil && !$0.exerciseText.trimmingCharacters(in: .whitespaces).isEmpty
        }
        return isWorkout ? .workout(trimmed) : .search(trimmed)
    }
    
    /// A box that is multi-line only because Return was just pressed once at the end of a single
    /// line: that's "submit", not a newline. Returns the text without the newline, or nil if the
    /// text is a genuine multi-line paste (or has no trailing newline).
    static func submittedText(from text: String) -> String? {
        guard text.hasSuffix("\n") else { return nil }
        let body = String(text.dropLast())
        return body.contains("\n") ? nil : body
    }
}
