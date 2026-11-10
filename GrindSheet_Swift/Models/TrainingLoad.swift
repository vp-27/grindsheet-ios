import Foundation
import HealthKit
import SwiftUI

// MARK: - Training Load
struct TrainingLoadData {
    let currentLoad: Double       // 0-100+ scale (combined)
    let trend: LoadTrend
    let weeklyWorkouts: Int       // HealthKit cardio workouts count
    let weeklyMinutes: Double     // ALL HealthKit minutes (cardio + strength)
    let sevenDayLoad: Double
    let twentyEightDayLoad: Double
    
    // Exercise log specific metrics (from GrindSheet)
    let strengthSessions: Int      // Unique days with logged exercises
    let totalVolume: Double        // Total weight lifted (weight × sets × reps; 3 × 10 assumed when not logged)
    let exercisesLogged: Int       // Total exercise logs this week
    
    // Watch-tracked strength workout metrics
    let strengthMinutes: Double    // Minutes from watch-tracked strength workouts
    
    // Historical data for chart (last 14 days)
    let dailyLoadHistory: [DailyLoad]
    
    struct DailyLoad: Identifiable {
        var id: Date { date }
        let date: Date
        let strengthLoad: Double
        let cardioLoad: Double
        var totalLoad: Double { strengthLoad + cardioLoad }
    }
    
    enum LoadTrend: String {
        case increasing = "Increasing"
        case steady = "Steady"
        case decreasing = "Decreasing"
        
        var icon: String {
            switch self {
            case .increasing: return "arrow.up.right"
            case .steady: return "arrow.right"
            case .decreasing: return "arrow.down.right"
            }
        }
    }
    
    var loadLevel: LoadLevel {
        LoadLevel.allCases.last { currentLoad.rounded() >= Double($0.lowerBound) } ?? .veryLow
    }

    enum LoadLevel: Int, CaseIterable {
        case veryLow = 0
        case low = 20
        case moderate = 40
        case high = 60
        case veryHigh = 80

        var lowerBound: Int { rawValue }

        var title: String {
            switch self {
            case .veryLow: "Very Low"
            case .low: "Low"
            case .moderate: "Moderate"
            case .high: "High"
            case .veryHigh: "Very High"
            }
        }

        /// Cool to hot: how much activity the app counted, not good vs. bad.
        var color: Color {
            switch self {
            case .veryLow: Color(UIColor.systemGray)
            case .low: Color(UIColor.systemBlue)
            case .moderate: Color(UIColor.systemGreen)
            case .high: Color(UIColor.systemOrange)
            case .veryHigh: Color(UIColor.systemRed)
            }
        }

        var rangeLabel: String {
            guard let next = Self.allCases.first(where: { $0.lowerBound > lowerBound }) else {
                return "\(lowerBound)+"
            }
            return "\(lowerBound)–\(next.lowerBound - 1)"
        }
    }

    static let empty = TrainingLoadData(
        currentLoad: 0,
        trend: .steady,
        weeklyWorkouts: 0,
        weeklyMinutes: 0,
        sevenDayLoad: 0,
        twentyEightDayLoad: 0,
        strengthSessions: 0,
        totalVolume: 0,
        exercisesLogged: 0,
        strengthMinutes: 0,
        dailyLoadHistory: []
    )
    
    // MARK: - Strength workout types (watch-tracked)
    static let strengthWorkoutTypes: Set<HKWorkoutActivityType> = [
        .traditionalStrengthTraining,
        .functionalStrengthTraining,
        .coreTraining,
        .flexibility,
        .cooldown
    ]
    
    // MARK: - Combined calculation from HealthKit + Exercise Logs
    /// Training Load Calculation Strategy:
    /// - GrindSheet logs → Exercise details (which exercises, weights, volume)
    /// - Apple Watch → Duration & Calories (for ALL workouts, including strength)
    /// 
    /// This avoids double-counting while using the best data from each source:
    /// - We DON'T count "number of strength workouts" from HealthKit (GrindSheet has this)
    /// - We DO use duration/calories from strength workouts (watch tracks this, GrindSheet doesn't)
    static func calculate(from workouts: [HKWorkout], exerciseLogs: [ExerciseLog] = []) -> TrainingLoadData {
        let calendar = Calendar.current
        let now = Date()
        
        // Define our time periods
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: now)!
        let twentyEightDaysAgo = calendar.date(byAdding: .day, value: -28, to: now)!
        
        // ========== SEPARATE WORKOUTS BY TYPE ==========
        let allRecentWorkouts = workouts.filter { $0.startDate >= sevenDaysAgo }
        let allOlderWorkouts = workouts.filter { $0.startDate >= twentyEightDaysAgo && $0.startDate < sevenDaysAgo }
        
        // Cardio workouts (non-strength)
        let recentCardioWorkouts = allRecentWorkouts.filter { !strengthWorkoutTypes.contains($0.workoutActivityType) }
        let olderCardioWorkouts = allOlderWorkouts.filter { !strengthWorkoutTypes.contains($0.workoutActivityType) }
        
        // Strength workouts from watch (for duration/calories only)
        let recentStrengthWorkouts = allRecentWorkouts.filter { strengthWorkoutTypes.contains($0.workoutActivityType) }
        
        // ========== EXERCISE LOGS (Strength Training from GrindSheet) ==========
        let recentLogs = exerciseLogs.filter { $0.timestamp >= sevenDaysAgo }
        let olderLogs = exerciseLogs.filter { $0.timestamp >= twentyEightDaysAgo && $0.timestamp < sevenDaysAgo }
        
        // --- 1. CORE CALCULATION FUNCTIONS --- //
        
        // Calculates Cardio Load for a list of workouts.
        func cardioLoadScore(for cardioWorkouts: [HKWorkout]) -> Double {
            return cardioWorkouts.reduce(0) { total, workout in
                let minutes = workout.duration / 60
                guard minutes > 0 else { return total }
                let calories = workout.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0
                
                let intensity: Double
                if calories > 0 {
                    // 10 cals/min is a solid baseline for 1.0 intensity (e.g. running).
                    // A light 60min walk (150 cal) = 0.25 intensity.
                    intensity = min((calories / minutes) / 10.0, 2.0)
                } else {
                    // Default to light activity if no calorie data to avoid overly generous load
                    intensity = 0.3
                }
                
                return total + (minutes * intensity)
            }
        }
        
        // Calculates Strength Load for a given set of logs and optional watch workouts
        func strengthLoadScore(logs: [ExerciseLog], watchWorkouts: [HKWorkout]) -> Double {
            var score = 0.0
            
            let logDays = Set(logs.map { calendar.startOfDay(for: $0.timestamp) })
            
            if !logs.isEmpty {
                // Volume component: 1 load unit per 1000 lbs lifted
                let totalVolume = logs.reduce(0.0) { $0 + $1.volume }   // weight × sets × reps (3 × 10 when not logged)
                let volumeScore = totalVolume / 1000.0
                
                // Frequency component
                let frequencyScore = Double(logDays.count) * 5.0
                
                // Variety component
                let uniqueExercises = Set(logs.map { $0.exerciseId }).count
                let varietyScore = Double(uniqueExercises) * 1.5
                
                score += volumeScore + frequencyScore + varietyScore
            }
            
            // To prevent double counting, only use watch strength workouts on days where NO GrindSheet logs exist.
            // GrindSheet is the source of truth; the watch fills in the gaps (e.g., forgotten logs, core workouts).
            let exclusiveWatchWorkouts = watchWorkouts.filter { workout in
                let workoutDay = calendar.startOfDay(for: workout.startDate)
                return !logDays.contains(workoutDay)
            }
            
            // Watch strength workouts bonus (only for un-logged days)
            let watchBonus = exclusiveWatchWorkouts.reduce(0.0) { total, workout in
                let minutes = workout.duration / 60
                guard minutes > 0 else { return total }
                let calories = workout.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0
                
                let intensity: Double
                if calories > 0 {
                    intensity = min((calories / minutes) / 8.0, 1.5)
                } else {
                    intensity = 0.3
                }
                
                // Full weight (1.0) instead of 0.4, because it's the only strength data for this day
                return total + (minutes * intensity) 
            }
            
            score += watchBonus
            return score
        }

        // --- 2. ACUTE (7-DAY) LOAD --- //
        let acuteCardioLoad = cardioLoadScore(for: recentCardioWorkouts)
        let acuteStrengthLoad = strengthLoadScore(logs: recentLogs, watchWorkouts: recentStrengthWorkouts)
        
        // Combine and normalize to a roughly 0-100 scale (but allow exceeding 100 for very high loads)
        let acuteTotalRaw = acuteCardioLoad + acuteStrengthLoad
        let combinedSevenDayLoad = acuteTotalRaw / 2.5
        
        // --- 3. CHRONIC (28-DAY TO 7-DAY) LOAD --- //
        // Calculate the older 3 weeks accurately by taking the 7-day average to fix ACWR flaw
        var chronicRawWeeklyLoads: [Double] = []
        for weekOffset in 1...3 {
            let start = calendar.date(byAdding: .day, value: -(weekOffset + 1) * 7, to: now)!
            let end = calendar.date(byAdding: .day, value: -weekOffset * 7, to: now)!
            
            let weekLogs = olderLogs.filter { $0.timestamp >= start && $0.timestamp < end }
            let weekCardioWorkouts = olderCardioWorkouts.filter { $0.startDate >= start && $0.startDate < end }
            let weekStrengthWorkouts = allOlderWorkouts.filter { strengthWorkoutTypes.contains($0.workoutActivityType) && $0.startDate >= start && $0.startDate < end }
            
            let weekCardioLoad = cardioLoadScore(for: weekCardioWorkouts)
            let weekStrengthLoad = strengthLoadScore(logs: weekLogs, watchWorkouts: weekStrengthWorkouts)
            
            let weekTotalLoad = (weekCardioLoad + weekStrengthLoad) / 2.5
            chronicRawWeeklyLoads.append(weekTotalLoad)
        }
        
        let combinedOlderLoad = chronicRawWeeklyLoads.isEmpty ? 0 : chronicRawWeeklyLoads.reduce(0, +) / Double(chronicRawWeeklyLoads.count)
        
        // --- 4. DAILY LOAD HISTORY (LAST 14 DAYS) --- //
        var dailyHistory: [DailyLoad] = []
        for dayOffset in (0..<14).reversed() {
            let targetDate = calendar.date(byAdding: .day, value: -dayOffset, to: now)!
            let dayStart = calendar.startOfDay(for: targetDate)
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)!
            
            let dayLogs = exerciseLogs.filter { $0.timestamp >= dayStart && $0.timestamp < dayEnd }
            let dayCardioWorkouts = workouts.filter { 
                !strengthWorkoutTypes.contains($0.workoutActivityType) && 
                $0.startDate >= dayStart && $0.startDate < dayEnd 
            }
            let dayStrengthWorkouts = workouts.filter { 
                strengthWorkoutTypes.contains($0.workoutActivityType) && 
                $0.startDate >= dayStart && $0.startDate < dayEnd 
            }
            
            // Daily estimates use the same scale. Weekly exercise variety is counted across the full week.
            let dayCardioLoad = cardioLoadScore(for: dayCardioWorkouts) / 2.5
            let dayStrengthLoad = strengthLoadScore(logs: dayLogs, watchWorkouts: dayStrengthWorkouts) / 2.5
            
            dailyHistory.append(DailyLoad(
                date: dayStart,
                strengthLoad: dayStrengthLoad,
                cardioLoad: dayCardioLoad
            ))
        }
        
        // --- 5. TREND AND FINAL METRICS --- //
        let currentLoad = combinedSevenDayLoad
        
        let trend: LoadTrend
        if combinedOlderLoad < 10 && combinedSevenDayLoad < 10 {
            trend = .steady
        } else if combinedSevenDayLoad > combinedOlderLoad * 1.15 {
            trend = .increasing
        } else if combinedSevenDayLoad < combinedOlderLoad * 0.85 {
            trend = .decreasing
        } else {
            trend = .steady
        }
        
        // ========== STATS ==========
        let weeklyWorkouts = recentCardioWorkouts.count
        
        let weeklyMinutes = allRecentWorkouts.reduce(0) { $0 + $1.duration } / 60
        
        let strengthMinutes = recentStrengthWorkouts.reduce(0) { $0 + $1.duration } / 60
        
        let strengthSessions = Set(recentLogs.map { calendar.startOfDay(for: $0.timestamp) }).count
        let totalVolume = recentLogs.reduce(0.0) { $0 + $1.volume }
        let exercisesLogged = recentLogs.count
        
        
        return TrainingLoadData(
            currentLoad: currentLoad,
            trend: trend,
            weeklyWorkouts: weeklyWorkouts,
            weeklyMinutes: weeklyMinutes,
            sevenDayLoad: combinedSevenDayLoad,
            twentyEightDayLoad: combinedOlderLoad,
            strengthSessions: strengthSessions,
            totalVolume: totalVolume,
            exercisesLogged: exercisesLogged,
            strengthMinutes: strengthMinutes,
            dailyLoadHistory: dailyHistory
        )
    }
}

// MARK: - Plain-language guidance

extension TrainingLoadData {
    struct Advice {
        let headline: String
        let detail: String
    }
    
    /// A short nudge based on the level and whether this week is above or below your usual.
    /// General activity guidance, not medical advice.
    var advice: Advice {
        guard dailyLoadHistory.contains(where: { $0.totalLoad > 0 }) else {
            return Advice(
                headline: "No load yet",
                detail: "Log a lift, or connect Apple Health to bring in your workouts, and your load will start building."
            )
        }
        
        switch loadLevel {
        case .veryLow:
            return trend == .decreasing
                ? Advice(headline: "You've eased off", detail: "Well below your usual week. A good time to get back under the bar.")
                : Advice(headline: "Light week", detail: "Plenty of room to train. Pick a lift and log it.")
        case .low:
            return trend == .decreasing
                ? Advice(headline: "Lighter than usual", detail: "You have room to add a session without overdoing it.")
                : Advice(headline: "Room to push", detail: "An easy week so far. You can add a session without overreaching.")
        case .moderate:
            return Advice(headline: "Right in the zone", detail: "A solid, sustainable load. Keep this rhythm going.")
        case .high:
            return trend == .increasing
                ? Advice(headline: "Ramping up fast", detail: "Your load is climbing quickly. Sleep and food matter most right now.")
                : Advice(headline: "Heavy week", detail: "You're working hard. One lighter day will help you stay fresh.")
        case .veryHigh:
            return Advice(headline: "Time to recover", detail: "A very heavy week. An easy or rest day will help you come back stronger.")
        }
    }
    
    /// This week as a share of your usual week (the average of the three weeks before), e.g. 1.2 = 20% above.
    var versusUsual: Double? {
        twentyEightDayLoad >= 1 ? sevenDayLoad / twentyEightDayLoad : nil
    }
}
