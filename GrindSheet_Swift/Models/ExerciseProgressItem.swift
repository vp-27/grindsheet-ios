import Foundation

/// Summary row for an exercise in the dashboard feed (latest weight, trend, PR flag).
struct ExerciseProgressItem: Identifiable {
    /// Stable identity (an exercise appears once) so SwiftUI can diff rows across renders.
    var id: UUID { exercise.id }
    let exercise: Exercise
    let currentWeight: Double
    let percentGain: Double?
    let isPR: Bool
    let lastLogTimestamp: Date
    let miniChartData: [Double]
}
