import Foundation

/// Ranks exercises from a user's logs without storing a separate workout history.
struct WorkoutExerciseHistory {
    private static let workoutGap: TimeInterval = 2 * 60 * 60
    private static let recentWindow: TimeInterval = 14 * 24 * 60 * 60

    let mostLogged: [UUID]
    private let logsByExercise: [UUID: [ExerciseLog]]
    private let followersByExercise: [UUID: [UUID]]
    private let latestExerciseID: UUID?
    private let latestTimestamp: Date?

    init(logsByExercise: [UUID: [ExerciseLog]]) {
        self.logsByExercise = logsByExercise
        let ranked = logsByExercise.sorted { lhs, rhs in
            if lhs.value.count != rhs.value.count { return lhs.value.count > rhs.value.count }
            if lhs.value.first?.timestamp != rhs.value.first?.timestamp {
                return (lhs.value.first?.timestamp ?? .distantPast) > (rhs.value.first?.timestamp ?? .distantPast)
            }
            return lhs.key.uuidString < rhs.key.uuidString
        }.map(\.key)
        mostLogged = ranked

        var exercisesByTimestamp: [Date: Set<UUID>] = [:]
        for logs in logsByExercise.values {
            for log in logs {
                exercisesByTimestamp[log.timestamp, default: []].insert(log.exerciseId)
            }
        }

        var transitionCounts: [UUID: [UUID: Int]] = [:]
        var workoutTransitions: [UUID: Set<UUID>] = [:]
        var previousExerciseID: UUID?
        var previousTimestamp: Date?

        for (timestamp, exerciseIDs) in exercisesByTimestamp.sorted(by: { $0.key < $1.key }) {
            if let previousTimestamp, timestamp.timeIntervalSince(previousTimestamp) > Self.workoutGap {
                workoutTransitions.removeAll()
                previousExerciseID = nil
            }

            // Batch imports can share one timestamp across exercises. Their order is unknown.
            let exerciseID = exerciseIDs.count == 1 ? exerciseIDs.first : nil
            if let from = previousExerciseID, let to = exerciseID, from != to,
               workoutTransitions[from, default: []].insert(to).inserted {
                transitionCounts[from, default: [:]][to, default: 0] += 1
            }

            previousExerciseID = exerciseID
            previousTimestamp = timestamp
        }

        let frequencyRank = Dictionary(uniqueKeysWithValues: ranked.enumerated().map { ($0.element, $0.offset) })
        followersByExercise = transitionCounts.mapValues { counts in
            counts.filter { $0.value >= 2 }.sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return frequencyRank[lhs.key, default: Int.max] < frequencyRank[rhs.key, default: Int.max]
            }.map(\.key)
        }
        latestExerciseID = previousExerciseID
        latestTimestamp = previousTimestamp
    }

    func suggestions(at date: Date = .now) -> (after: UUID, followers: [UUID])? {
        guard let latestExerciseID, let latestTimestamp,
              (0...Self.workoutGap).contains(date.timeIntervalSince(latestTimestamp)),
              let followers = followersByExercise[latestExerciseID], !followers.isEmpty else { return nil }
        return (latestExerciseID, followers)
    }

    func recommendations(from exerciseIDs: [UUID], at date: Date = .now) -> [UUID] {
        var available = Set(exerciseIDs)
        var recommendations: [UUID] = []

        if let next = suggestions(at: date)?.followers.first(where: { available.contains($0) }) {
            recommendations.append(next)
            available.remove(next)
        }
        if let frequent = mostLogged.first(where: { available.contains($0) }) {
            recommendations.append(frequent)
            available.remove(frequent)
        }

        let cutoff = date.addingTimeInterval(-Self.recentWindow)
        var recentExercise: UUID?
        var highestRecentCount = 0
        for id in mostLogged where available.contains(id) {
            let count = logsByExercise[id, default: []]
                .drop(while: { $0.timestamp > date })
                .prefix(while: { $0.timestamp >= cutoff }).count
            if count > highestRecentCount {
                recentExercise = id
                highestRecentCount = count
            }
        }
        if let recentExercise {
            recommendations.append(recentExercise)
            available.remove(recentExercise)
        }

        for id in mostLogged + exerciseIDs where available.remove(id) != nil {
            recommendations.append(id)
            if recommendations.count == 4 { break }
        }
        return recommendations
    }
}
