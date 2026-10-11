import Foundation

struct Progress: Identifiable, Codable {
    var id: UUID { exercise.id } // Use exercise ID as stable identity
    let exercise: Exercise
    let currentWeight: Double
    let previousWeight: Double?
    let startingWeight: Double?
    let personalRecord: Double
    let percentGainFromPrevious: Double?
    let percentGainFromStart: Double?
    let weightUnit: String
}

struct ProgressChartDataPoint: Identifiable {
    /// Stable identity: every chart builder emits at most one point per day, so the date
    /// is a safe id. A random UUID here changed on every recomputation, which broke
    /// selection comparison during scrubbing (and made haptics fire on every drag event).
    var id: Date { date }
    let date: Date
    let weight: Double?
    let percentGain: Double?
    // For multi-line charts (categories)
    let categoryValues: [String: Double]?
    // Track which series were actually logged on this date (vs forward-filled)
    let activeSeriesOnDate: Set<String>?
    
    init(date: Date, weight: Double?, percentGain: Double?, categoryValues: [String: Double]?, activeSeriesOnDate: Set<String>? = nil) {
        self.date = date
        self.weight = weight
        self.percentGain = percentGain
        self.categoryValues = categoryValues
        self.activeSeriesOnDate = activeSeriesOnDate
    }
}
