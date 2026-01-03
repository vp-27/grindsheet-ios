import Foundation
import HealthKit

// MARK: - Activity Rings Data
struct ActivityRingsData {
    let moveCalories: Double      // Active energy burned
    let moveGoal: Double          // Move goal in calories
    let exerciseMinutes: Double   // Exercise minutes
    let exerciseGoal: Double      // Exercise goal (usually 30 min)
    let standHours: Double        // Stand hours
    let standGoal: Double         // Stand goal (usually 12 hours)
    
    var moveProgress: Double {
        guard moveGoal > 0 else { return 0 }
        return min(moveCalories / moveGoal, 2.0) // Cap at 200%
    }
    
    var exerciseProgress: Double {
        guard exerciseGoal > 0 else { return 0 }
        return min(exerciseMinutes / exerciseGoal, 2.0)
    }
    
    var standProgress: Double {
        guard standGoal > 0 else { return 0 }
        return min(standHours / standGoal, 2.0)
    }
    
    static let empty = ActivityRingsData(
        moveCalories: 0,
        moveGoal: 500,
        exerciseMinutes: 0,
        exerciseGoal: 30,
        standHours: 0,
        standGoal: 12
    )
    
    init(from summary: HKActivitySummary) {
        self.moveCalories = summary.activeEnergyBurned.doubleValue(for: .kilocalorie())
        self.moveGoal = summary.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie())
        self.exerciseMinutes = summary.appleExerciseTime.doubleValue(for: .minute())
        self.exerciseGoal = summary.appleExerciseTimeGoal.doubleValue(for: .minute())
        self.standHours = summary.appleStandHours.doubleValue(for: .count())
        self.standGoal = summary.appleStandHoursGoal.doubleValue(for: .count())
    }
    
    init(moveCalories: Double, moveGoal: Double, exerciseMinutes: Double, exerciseGoal: Double, standHours: Double, standGoal: Double) {
        self.moveCalories = moveCalories
        self.moveGoal = moveGoal
        self.exerciseMinutes = exerciseMinutes
        self.exerciseGoal = exerciseGoal
        self.standHours = standHours
        self.standGoal = standGoal
    }
}

// MARK: - Today's Health Metrics
struct TodayHealthMetrics {
    var activeCalories: Double = 0
    var steps: Double = 0
    var exerciseMinutes: Double = 0
    var standHours: Double = 0
    var heartRate: Double = 0
    var restingHeartRate: Double = 0
    var sleepHours: Double = 0
    var distance: Double = 0
    
    static let empty = TodayHealthMetrics()
}

// MARK: - Workout Summary
struct WorkoutSummary: Identifiable {
    let id: UUID
    let activityType: HKWorkoutActivityType
    let startDate: Date
    let endDate: Date
    let duration: TimeInterval
    let calories: Double
    let distance: Double?
    let averageHeartRate: Double?
    
    var durationFormatted: String {
        let minutes = Int(duration / 60)
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        
        if hours > 0 {
            return "\(hours)h \(remainingMinutes)m"
        }
        return "\(minutes)m"
    }
    
    var activityName: String {
        switch activityType {
        case .running: return "Run"
        case .walking: return "Walk"
        case .cycling: return "Cycle"
        case .swimming: return "Swim"
        case .traditionalStrengthTraining: return "Strength"
        case .functionalStrengthTraining: return "Functional"
        case .coreTraining: return "Core"
        case .highIntensityIntervalTraining: return "HIIT"
        case .yoga: return "Yoga"
        case .pilates: return "Pilates"
        case .elliptical: return "Elliptical"
        case .rowing: return "Row"
        case .stairClimbing: return "Stairs"
        case .hiking: return "Hike"
        case .dance: return "Dance"
        case .cooldown: return "Cooldown"
        case .mixedCardio: return "Cardio"
        default: return "Workout"
        }
    }
    
    var activityIcon: String {
        switch activityType {
        case .running: return "figure.run"
        case .walking: return "figure.walk"
        case .cycling: return "figure.outdoor.cycle"
        case .swimming: return "figure.pool.swim"
        case .traditionalStrengthTraining: return "dumbbell.fill"
        case .functionalStrengthTraining: return "figure.strengthtraining.functional"
        case .coreTraining: return "figure.core.training"
        case .highIntensityIntervalTraining: return "figure.highintensity.intervaltraining"
        case .yoga: return "figure.yoga"
        case .pilates: return "figure.pilates"
        case .elliptical: return "figure.elliptical"
        case .rowing: return "figure.rowing"
        case .stairClimbing: return "figure.stairs"
        case .hiking: return "figure.hiking"
        case .dance: return "figure.dance"
        case .cooldown: return "figure.cooldown"
        case .mixedCardio: return "figure.mixed.cardio"
        default: return "figure.mixed.cardio"
        }
    }
    
    var activityColor: String {
        switch activityType {
        case .running: return "007AFF"
        case .walking: return "34C759"
        case .cycling: return "FF9500"
        case .swimming: return "00C7BE"
        case .traditionalStrengthTraining: return "FF9500"
        case .functionalStrengthTraining: return "FF9500"
        case .highIntensityIntervalTraining: return "FF2D55"
        case .yoga: return "5856D6"
        default: return "34C759"
        }
    }
    
    // Convenience aliases for easier access
    var icon: String { activityIcon }
    var type: String { activityName }
    var distanceValue: Double { distance ?? 0 }
    
    init(from workout: HKWorkout) {
        self.id = workout.uuid
        self.activityType = workout.workoutActivityType
        self.startDate = workout.startDate
        self.endDate = workout.endDate
        self.duration = workout.duration
        self.calories = workout.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0
        self.distance = workout.totalDistance?.doubleValue(for: .meter()) // Use meters for consistency
        self.averageHeartRate = nil // Would need separate query
    }
}

// MARK: - Training Load
struct TrainingLoadData {
    let currentLoad: Double       // 0-100+ scale (combined)
    let trend: LoadTrend
    let weeklyWorkouts: Int       // HealthKit cardio workouts count
    let weeklyMinutes: Double     // ALL HealthKit minutes (cardio + strength)
    let weeklyCalories: Double    // ALL HealthKit calories (cardio + strength)
    let sevenDayLoad: Double
    let twentyEightDayLoad: Double
    
    // Exercise log specific metrics (from GrindSheet)
    let strengthSessions: Int      // Unique days with logged exercises
    let totalVolume: Double        // Total weight lifted (weight × sets approximation)
    let exercisesLogged: Int       // Total exercise logs this week
    let strengthLoadContribution: Double  // Percentage of load from strength training
    
    // Watch-tracked strength workout metrics
    let strengthMinutes: Double    // Minutes from watch-tracked strength workouts
    let strengthCalories: Double   // Calories from watch-tracked strength workouts
    
    // Historical data for chart (last 14 days)
    let dailyLoadHistory: [DailyLoad]
    
    struct DailyLoad: Identifiable {
        let id = UUID()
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
        switch currentLoad {
        case 0..<20: return .veryLow
        case 20..<40: return .low
        case 40..<60: return .moderate
        case 60..<80: return .high
        case 80...: return .veryHigh
        default: return .moderate
        }
    }
    
    enum LoadLevel: String {
        case veryLow = "Very Low"
        case low = "Low"
        case moderate = "Moderate"
        case high = "High"
        case veryHigh = "Very High"
        
        var color: String {
            switch self {
            case .veryLow: return "64748B"   // Slate - neutral, clearly "low"
            case .low: return "6366F1"       // Indigo - distinct from all categories
            case .moderate: return "A855F7"   // Plum - unique purple shade
            case .high: return "F97316"       // Vibrant Orange (distinct from Chest yellow)
            case .veryHigh: return "DC2626"   // Crimson - darker red than Core
            }
        }
    }
    
    static let empty = TrainingLoadData(
        currentLoad: 0,
        trend: .steady,
        weeklyWorkouts: 0,
        weeklyMinutes: 0,
        weeklyCalories: 0,
        sevenDayLoad: 0,
        twentyEightDayLoad: 0,
        strengthSessions: 0,
        totalVolume: 0,
        exercisesLogged: 0,
        strengthLoadContribution: 0,
        strengthMinutes: 0,
        strengthCalories: 0,
        dailyLoadHistory: []
    )
    
    // MARK: - Strength workout types (watch-tracked)
    private static let strengthWorkoutTypes: Set<HKWorkoutActivityType> = [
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
        let olderStrengthWorkouts = allOlderWorkouts.filter { strengthWorkoutTypes.contains($0.workoutActivityType) }
        
        // ========== HEALTHKIT LOAD SCORES ==========
        // Duration × intensity factor
        func healthKitLoadScore(for workouts: [HKWorkout]) -> Double {
            return workouts.reduce(0) { total, workout in
                let minutes = workout.duration / 60
                let calories = workout.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0
                let intensity = calories > 0 ? min(calories / minutes / 10, 2.0) : 1.0
                return total + (minutes * intensity)
            }
        }
        
        // Cardio load (full score - this is unique data)
        let cardioSevenDayLoad = healthKitLoadScore(for: recentCardioWorkouts)
        let cardioOlderLoad = healthKitLoadScore(for: olderCardioWorkouts) / 3.0
        
        // Strength workout duration/calorie bonus (supplements GrindSheet data)
        // Use a smaller weight since GrindSheet volume is the primary strength metric
        let watchStrengthBonus = healthKitLoadScore(for: recentStrengthWorkouts) * 0.3
        let watchStrengthBonusOlder = healthKitLoadScore(for: olderStrengthWorkouts) * 0.3 / 3.0
        
        // ========== EXERCISE LOGS (Strength Training from GrindSheet) ==========
        let recentLogs = exerciseLogs.filter { $0.timestamp >= sevenDaysAgo }
        let olderLogs = exerciseLogs.filter { $0.timestamp >= twentyEightDaysAgo && $0.timestamp < sevenDaysAgo }
        
        // Strength training load from logged exercises
        func strengthLoadScore(for logs: [ExerciseLog]) -> Double {
            guard !logs.isEmpty else { return 0 }
            
            // 1. Volume component: total weight lifted
            let totalVolume = logs.reduce(0.0) { $0 + ($1.weight * 30) }
            let volumeScore = min(totalVolume / 50000, 50)
            
            // 2. Frequency component: unique training days
            let uniqueDays = Set(logs.map { calendar.startOfDay(for: $0.timestamp) }).count
            let frequencyScore = Double(uniqueDays) * 5
            
            // 3. Exercise variety
            let uniqueExercises = Set(logs.map { $0.exerciseId }).count
            let varietyScore = Double(uniqueExercises) * 2
            
            // 4. Intensity bonus
            let avgWeight = logs.reduce(0.0) { $0 + $1.weight } / Double(logs.count)
            let intensityScore = min(avgWeight / 50, 10)
            
            return volumeScore + frequencyScore + varietyScore + intensityScore
        }
        
        let grindsheetStrengthLoad = strengthLoadScore(for: recentLogs)
        let grindsheetStrengthOlderLoad = strengthLoadScore(for: olderLogs) / 3.0
        
        // Combined strength load = GrindSheet (primary) + Watch duration/calories (bonus)
        let strengthSevenDayLoad = grindsheetStrengthLoad + watchStrengthBonus
        let strengthOlderLoad = grindsheetStrengthOlderLoad + watchStrengthBonusOlder
        
        // ========== DAILY LOAD HISTORY (last 14 days) ==========
        var dailyHistory: [DailyLoad] = []
        
        // Helper for single-day strength load
        func strengthLoadScoreForDay(logs: [ExerciseLog], strengthWorkouts: [HKWorkout]) -> Double {
            var score: Double = 0
            
            // GrindSheet component
            if !logs.isEmpty {
                let volume = logs.reduce(0.0) { $0 + ($1.weight * 30) }
                let volumeScore = min(volume / 10000, 15)
                let exerciseCount = Double(logs.count)
                score += volumeScore + (exerciseCount * 1.5)
            }
            
            // Watch duration/calorie bonus
            let watchBonus = healthKitLoadScore(for: strengthWorkouts) * 0.3 / 5.0
            score += watchBonus
            
            return score
        }
        
        for dayOffset in (0..<14).reversed() {
            let targetDate = calendar.date(byAdding: .day, value: -dayOffset, to: now)!
            let dayStart = calendar.startOfDay(for: targetDate)
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)!
            
            // Strength load for this day
            let dayLogs = exerciseLogs.filter { $0.timestamp >= dayStart && $0.timestamp < dayEnd }
            let dayStrengthWorkouts = workouts.filter { 
                strengthWorkoutTypes.contains($0.workoutActivityType) && 
                $0.startDate >= dayStart && $0.startDate < dayEnd 
            }
            let dayStrengthLoad = strengthLoadScoreForDay(logs: dayLogs, strengthWorkouts: dayStrengthWorkouts)
            
            // Cardio load for this day
            let dayCardioWorkouts = workouts.filter { 
                !strengthWorkoutTypes.contains($0.workoutActivityType) && 
                $0.startDate >= dayStart && $0.startDate < dayEnd 
            }
            let dayCardioLoad = healthKitLoadScore(for: dayCardioWorkouts) / 5.0
            
            dailyHistory.append(DailyLoad(
                date: dayStart,
                strengthLoad: dayStrengthLoad,
                cardioLoad: dayCardioLoad
            ))
        }
        
        // ========== COMBINED LOAD ==========
        // Weight strength training more heavily since this is a strength training app
        let combinedSevenDayLoad = (strengthSevenDayLoad * 0.6) + (cardioSevenDayLoad * 0.4)
        let combinedOlderLoad = (strengthOlderLoad * 0.6) + (cardioOlderLoad * 0.4)
        
        let currentLoad = min(combinedSevenDayLoad, 100)
        
        // Trend
        let trend: LoadTrend
        if combinedSevenDayLoad > combinedOlderLoad * 1.2 {
            trend = .increasing
        } else if combinedSevenDayLoad < combinedOlderLoad * 0.8 {
            trend = .decreasing
        } else {
            trend = .steady
        }
        
        // ========== STATS ==========
        // Cardio workout count (strength sessions come from GrindSheet)
        let weeklyWorkouts = recentCardioWorkouts.count
        
        // Minutes and calories from ALL workouts (both are watch-tracked, no double counting)
        let weeklyMinutes = allRecentWorkouts.reduce(0) { $0 + $1.duration } / 60
        let weeklyCalories = allRecentWorkouts.reduce(0) { $0 + ($1.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0) }
        
        // Strength-specific watch data
        let strengthMinutes = recentStrengthWorkouts.reduce(0) { $0 + $1.duration } / 60
        let strengthCalories = recentStrengthWorkouts.reduce(0) { $0 + ($1.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0) }
        
        // GrindSheet stats
        let strengthSessions = Set(recentLogs.map { calendar.startOfDay(for: $0.timestamp) }).count
        let totalVolume = recentLogs.reduce(0.0) { $0 + ($1.weight * 30) }
        let exercisesLogged = recentLogs.count
        
        // Contribution percentage (based on load contribution)
        let totalRawLoad = strengthSevenDayLoad + cardioSevenDayLoad
        let strengthContribution = totalRawLoad > 0 ? (strengthSevenDayLoad / totalRawLoad) * 100 : (exercisesLogged > 0 ? 100 : 0)
        
        return TrainingLoadData(
            currentLoad: currentLoad,
            trend: trend,
            weeklyWorkouts: weeklyWorkouts,
            weeklyMinutes: weeklyMinutes,
            weeklyCalories: weeklyCalories,
            sevenDayLoad: combinedSevenDayLoad,
            twentyEightDayLoad: combinedOlderLoad,
            strengthSessions: strengthSessions,
            totalVolume: totalVolume,
            exercisesLogged: exercisesLogged,
            strengthLoadContribution: strengthContribution,
            strengthMinutes: strengthMinutes,
            strengthCalories: strengthCalories,
            dailyLoadHistory: dailyHistory
        )
    }
}

// MARK: - Health Metric Type
enum HealthMetricType: String, CaseIterable {
    case activeCalories = "Active Calories"
    case steps = "Steps"
    case exerciseTime = "Exercise"
    case heartRate = "Heart Rate"
    case sleep = "Sleep"
    case distance = "Distance"
    
    var label: String { rawValue }
    
    var icon: String {
        switch self {
        case .activeCalories: return "flame.fill"
        case .steps: return "figure.walk"
        case .exerciseTime: return "figure.run"
        case .heartRate: return "heart.fill"
        case .sleep: return "bed.double.fill"
        case .distance: return "map.fill"
        }
    }
    
    var color: String {
        switch self {
        case .activeCalories: return "FF2D55"
        case .steps: return "FF9500"
        case .exerciseTime: return "34C759"
        case .heartRate: return "FF2D55"
        case .sleep: return "5856D6"
        case .distance: return "00C7BE"
        }
    }
    
    var unit: String {
        switch self {
        case .activeCalories: return "kcal"
        case .steps: return "steps"
        case .exerciseTime: return "min"
        case .heartRate: return "bpm"
        case .sleep: return "hrs"
        case .distance: return "mi"
        }
    }
    
    func format(value: Double) -> String {
        switch self {
        case .steps:
            return Int(value).formatted()
        case .sleep:
            return String(format: "%.1f", value)
        case .distance:
            return String(format: "%.2f", value)
        default:
            return Int(value).formatted()
        }
    }
}
