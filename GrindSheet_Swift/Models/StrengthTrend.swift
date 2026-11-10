import Foundation

/// "Am I getting stronger?" across several lifts (everything, or one category).
///
/// Each lift is measured against *its own* baseline, so a 400 lb squat and a 25 lb curl are
/// comparable. The lifts are then averaged with equal weight, like an index fund: every lift
/// gets one vote, and each lift's change is capped at +/-100% so one odd log (or a bodyweight
/// move that became weighted) can't dominate. (A median was tried first and hid real progress:
/// when more than half your lifts sit at the same weight, the middle lift is always 0%.)
/// The measure is the heaviest weight logged each day: the only number every log has, which keeps
/// old logs and logs with reps comparable.
struct StrengthTrend: Equatable {
    struct Point: Identifiable, Equatable {
        var id: Date { date }
        let date: Date
        /// Average % change across the lifts counted by this date (each capped at +/-100%).
        let averageChange: Double
        /// Lifts whose latest weight is above their baseline, out of `liftsCompared`.
        let liftsUp: Int
        let liftsCompared: Int
        /// Personal records set from the start of the range up to and including this date.
        let recordsToDate: Int
    }
    
    /// One lift's heaviest logged weight per day, oldest first.
    struct LiftHistory {
        let id: UUID
        let name: String
        let sessions: [(day: Date, weight: Double)]
        
        init(id: UUID = UUID(), name: String = "", sessions: [(day: Date, weight: Double)]) {
            self.id = id
            self.name = name
            self.sessions = sessions
        }
    }
    
    /// Where one counted lift stands now, for the "which lifts?" breakdown. Not capped.
    struct LiftChange: Identifiable, Equatable {
        let id: UUID
        let name: String
        let startWeight: Double
        let currentWeight: Double
        let change: Double
    }
    
    let points: [Point]
    /// Sessions in the window that beat everything the lift had done before.
    let personalRecords: Int
    /// Every counted lift, biggest gain first.
    var lifts: [LiftChange] = []
    /// Lifts with history that can't be compared yet (logged once, or not trained in the range).
    var uncountedLifts = 0
    
    var latest: Point? { points.last }
    
    static let empty = StrengthTrend(points: [], personalRecords: 0)
    
    /// - Parameters:
    ///   - lifts: per-lift history (days already start-of-day).
    ///   - windowStart: first day of the window, or `nil` for all time.
    ///
    /// A lift only counts once it has a session *after* its baseline. A lift logged once, or not
    /// trained in the window, has nothing to compare, and counting it as "0%" would drag the
    /// median toward zero no matter how the other lifts are doing.
    static func compute(lifts: [LiftHistory], windowStart: Date?, calendar: Calendar = .current) -> StrengthTrend {
        let windowStartDay = windowStart.map { calendar.startOfDay(for: $0) }
        
        struct Tracked {
            let id: UUID
            let name: String
            let baseline: Double
            /// Sessions after the baseline, oldest first. Never empty.
            let comparisons: [(day: Date, weight: Double)]
        }
        
        var tracked: [Tracked] = []
        var recordDays: [Date] = []
        
        for lift in lifts {
            let sessions = lift.sessions.sorted { $0.day < $1.day }
            guard !sessions.isEmpty else { continue }
            
            // PRs: a session heavier than every earlier session of the same lift
            var best = 0.0
            for (index, session) in sessions.enumerated() {
                defer { best = max(best, session.weight) }
                guard index > 0, session.weight > best else { continue }
                if let windowStartDay, session.day < windowStartDay { continue }
                recordDays.append(session.day)
            }
            
            // Where the lift stood when the window opened (or its first session if it's new / all-time)
            let baselineSession: (day: Date, weight: Double)
            if let windowStartDay, let before = sessions.last(where: { $0.day < windowStartDay }) {
                baselineSession = before
            } else if let windowStartDay {
                guard let first = sessions.first(where: { $0.day >= windowStartDay }) else { continue }
                baselineSession = first
            } else {
                baselineSession = sessions[0]
            }
            guard baselineSession.weight > 0 else { continue }
            
            let comparisons = sessions.filter { $0.day > baselineSession.day }
            guard !comparisons.isEmpty else { continue }
            tracked.append(Tracked(id: lift.id, name: lift.name, baseline: baselineSession.weight, comparisons: comparisons))
        }
        
        let withHistory = lifts.filter { !$0.sessions.isEmpty }.count
        guard !tracked.isEmpty else {
            return StrengthTrend(points: [], personalRecords: recordDays.count, lifts: [], uncountedLifts: withHistory)
        }
        
        // One point on each day any counted lift trained
        let days = Set(tracked.flatMap { $0.comparisons.map(\.day) })
        
        let allPoints: [Point] = days.sorted().map { day in
            var changes: [Double] = []
            for lift in tracked {
                // A lift joins on its first comparison day; its value is its latest session on or before `day`
                guard let current = lift.comparisons.last(where: { $0.day <= day }) else { continue }
                let change = (current.weight - lift.baseline) / lift.baseline * 100
                changes.append(min(max(change, -Self.changeCap), Self.changeCap))
            }
            return Point(
                date: day,
                averageChange: changes.reduce(0, +) / Double(changes.count),
                liftsUp: changes.filter { $0 > 0.0001 }.count,
                liftsCompared: changes.count,
                recordsToDate: recordDays.filter { $0 <= day }.count
            )
        }
        
        // A trend needs a few lifts. Until that many can be compared, one lift's swings would pass
        // for "your strength", so the line starts once there are enough (or all there are, if fewer).
        let minimumLifts = min(Self.minimumLifts, tracked.count)
        let points = Array(allPoints.drop { $0.liftsCompared < minimumLifts })
        
        let changes = tracked.compactMap { lift -> LiftChange? in
            guard let current = lift.comparisons.last?.weight else { return nil }
            return LiftChange(
                id: lift.id, name: lift.name, startWeight: lift.baseline, currentWeight: current,
                change: (current - lift.baseline) / lift.baseline * 100
            )
        }.sorted { $0.change > $1.change }
        
        return StrengthTrend(
            points: points, personalRecords: recordDays.count,
            lifts: changes, uncountedLifts: withHistory - tracked.count
        )
    }
    
    private static let changeCap = 100.0
    private static let minimumLifts = 3
    
    /// The point closest to `date`, for chart selection.
    func closestPoint(to date: Date?) -> Point? {
        guard let date, !points.isEmpty else { return nil }
        return points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}
