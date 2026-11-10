import Foundation

struct Progress: Identifiable, Codable {
    var id: UUID { exercise.id } // Use exercise ID as stable identity
    let exercise: Exercise
    let currentWeight: Double
    let previousWeight: Double?
    let personalRecord: Double
    let percentGainFromPrevious: Double?
}

struct ProgressChartDataPoint: Identifiable, Equatable {
    var id: Date { date }
    let date: Date
    let weight: Double

    /// Chart points are ordered by day. Find the two neighbours without scanning the full range.
    static func closest(to date: Date?, in points: [Self]) -> Self? {
        guard let date, !points.isEmpty else { return nil }
        var low = 0
        var high = points.count
        while low < high {
            let middle = low + (high - low) / 2
            if points[middle].date < date {
                low = middle + 1
            } else {
                high = middle
            }
        }

        if low == 0 { return points.first }
        if low == points.count { return points.last }
        let previous = points[low - 1]
        let next = points[low]
        return date.timeIntervalSince(previous.date) <= next.date.timeIntervalSince(date) ? previous : next
    }

    static func change(in points: [Self], through selection: Self?) -> Double? {
        guard points.count >= 2, let first = points.first, first.weight > 0,
              let end = selection ?? points.last else { return nil }
        return (end.weight - first.weight) / first.weight * 100
    }
}
