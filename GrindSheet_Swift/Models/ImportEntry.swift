import Foundation

/// One editable row on the import review screen: what was written, what it was matched to,
/// and the values that will be saved.
struct ImportEntry: Identifiable {
    let id = UUID()
    let line: ParsedWorkoutLine
    /// Ranked suggestions from the matcher (best first), for the "change exercise" menu.
    var candidates: [ExerciseMatch]
    var exercise: Exercise?
    /// How sure the matcher was. `nil` once the user has chosen an exercise by hand.
    var confidence: ExerciseMatch.Confidence?
    var isAmbiguous: Bool
    
    var weightText: String
    var unit: WeightUnit
    var setsText: String
    var repsText: String
    var note: String
    var isIncluded: Bool
    
    /// Weight as typed, converted to pounds (the storage unit).
    var weightInLbs: Double? {
        guard let typed = weightText.parsedWeight, typed > 0 else { return nil }
        return unit.toLbs(typed)
    }
    
    var isSavable: Bool { exercise != nil && weightInLbs != nil }
    
    // MARK: - Building
    
    static func make(from lines: [ParsedWorkoutLine], exercises: [Exercise], defaultUnit: WeightUnit) -> [ImportEntry] {
        lines.map { line in
            let ranked = ExerciseMatcher.rank(line.exerciseText, in: exercises)
            let best = ranked.matches.first
            // Only adopt a match we're at least moderately sure about; weak guesses stay in the menu
            let adopted = (best?.confidence == .low) ? nil : best
            let unit = line.unit ?? defaultUnit
            
            var entry = ImportEntry(
                line: line,
                candidates: ranked.matches,
                exercise: adopted?.exercise,
                confidence: adopted?.confidence,
                isAmbiguous: ranked.isAmbiguous,
                weightText: line.weight.map { WeightUnit.formatValue($0) } ?? "",
                unit: unit,
                setsText: line.sets.map(String.init) ?? "",
                repsText: line.reps.map(String.init) ?? "",
                note: line.note ?? "",
                isIncluded: false
            )
            // Pre-select only rows that are complete and confidently matched
            entry.isIncluded = entry.isSavable && entry.confidence == .high && !entry.isAmbiguous
            return entry
        }
    }
    
    // MARK: - Storage mapping

    /// Sets and reps as typed, for the real `sets` / `reps` columns.
    var storedSets: Int? { Int(setsText).flatMap { $0 > 0 ? $0 : nil } }
    var storedReps: Int? { Int(repsText).flatMap { $0 > 0 ? $0 : nil } }

    /// The user's note. A line listing several different sets ("135×10, 185×5, 205×3") can't be
    /// expressed as one sets × reps pair, so that breakdown is kept in the note.
    var storedNote: String? {
        var parts: [String] = []
        
        let untouched = setsText == line.sets.map(String.init) ?? "" && repsText == line.reps.map(String.init) ?? ""
        if untouched, let detail = line.setsDetail {
            parts.append(detail)
        }
        
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
