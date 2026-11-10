import Foundation

struct ExerciseLog: Identifiable, Codable {
    let id: UUID
    let userId: UUID
    let exerciseId: UUID
    let weight: Double
    let timestamp: Date
    let note: String?
    let weightUnit: String?
    /// Optional: how many sets / reps per set. Absent on logs made without them.
    var sets: Int? = nil
    var reps: Int? = nil
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case exerciseId = "exercise_id"
        case weight
        case timestamp
        case note
        case weightUnit = "weight_unit"
        case sets
        case reps
    }
}

extension ExerciseLog {
    /// What Training Load assumes when a log has no sets or reps.
    static let assumedSets = 3
    static let assumedReps = 10

    /// Weight × sets × reps (pounds). Uses the real numbers when logged, otherwise the
    /// 3 × 10 assumption, so older logs keep contributing.
    var volume: Double {
        weight * Double(sets ?? Self.assumedSets) * Double(reps ?? Self.assumedReps)
    }

    /// "3 × 10", "3 sets" or "10 reps"; nil when neither was logged.
    var setsRepsText: String? {
        switch (sets, reps) {
        case let (sets?, reps?): return "\(sets) × \(reps)"
        case let (sets?, nil): return "\(sets) \(sets == 1 ? "set" : "sets")"
        case let (nil, reps?): return "\(reps) \(reps == 1 ? "rep" : "reps")"
        default: return nil
        }
    }
}
