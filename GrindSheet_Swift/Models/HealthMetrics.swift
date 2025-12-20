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
    
    init(from workout: HKWorkout) {
        self.id = workout.uuid
        self.activityType = workout.workoutActivityType
        self.startDate = workout.startDate
        self.endDate = workout.endDate
        self.duration = workout.duration
        self.calories = workout.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0
        self.distance = workout.totalDistance?.doubleValue(for: .mile())
        self.averageHeartRate = nil // Would need separate query
    }
}

// MARK: - Training Load
struct TrainingLoadData {
    let currentLoad: Double       // 0-100+ scale (combined)
    let trend: LoadTrend
    let weeklyWorkouts: Int       // HealthKit workouts
    let weeklyMinutes: Double     // HealthKit minutes
    let weeklyCalories: Double    // HealthKit calories
    let sevenDayLoad: Double
    let twentyEightDayLoad: Double
    
    // New: Exercise log specific metrics
    let strengthSessions: Int      // Unique days with logged exercises
    let totalVolume: Double        // Total weight lifted (weight × sets approximation)
    let exercisesLogged: Int       // Total exercise logs this week
    let strengthLoadContribution: Double  // Percentage of load from strength training
    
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
            case .veryLow: return "4A90D9"
            case .low: return "34C759"
            case .moderate: return "FFD60A"
            case .high: return "FF9500"
            case .veryHigh: return "FF3B30"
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
        strengthLoadContribution: 0
    )
    
    // MARK: - Combined calculation from HealthKit + Exercise Logs
    static func calculate(from workouts: [HKWorkout], exerciseLogs: [ExerciseLog] = []) -> TrainingLoadData {
        let calendar = Calendar.current
        let now = Date()
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: now)!
        let twentyEightDaysAgo = calendar.date(byAdding: .day, value: -28, to: now)!
        
        // ========== HEALTHKIT WORKOUTS ==========
        let recentWorkouts = workouts.filter { $0.startDate >= sevenDaysAgo }
        let olderWorkouts = workouts.filter { $0.startDate >= twentyEightDaysAgo && $0.startDate < sevenDaysAgo }
        
        // HealthKit load score (duration × intensity)
        func healthKitLoadScore(for workouts: [HKWorkout]) -> Double {
            return workouts.reduce(0) { total, workout in
                let minutes = workout.duration / 60
                let calories = workout.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0
                // Intensity factor: calories per minute, normalized
                let intensity = calories > 0 ? min(calories / minutes / 10, 2.0) : 1.0
                return total + (minutes * intensity)
            }
        }
        
        let healthKitSevenDayLoad = healthKitLoadScore(for: recentWorkouts)
        let healthKitOlderLoad = healthKitLoadScore(for: olderWorkouts) / 3.0
        
        // ========== EXERCISE LOGS (Strength Training) ==========
        let recentLogs = exerciseLogs.filter { $0.timestamp >= sevenDaysAgo }
        let olderLogs = exerciseLogs.filter { $0.timestamp >= twentyEightDaysAgo && $0.timestamp < sevenDaysAgo }
        
        // Strength training load calculation:
        // - Volume = weight × estimated sets (we approximate 3 sets per log)
        // - Frequency bonus = number of unique training days
        // - Progressive overload bonus = variance in weights (indicates pushing limits)
        func strengthLoadScore(for logs: [ExerciseLog]) -> Double {
            guard !logs.isEmpty else { return 0 }
            
            // 1. Volume component: total weight lifted (approximating 3 sets × 10 reps per log)
            //    This gives us "tonnage" which is a key strength training metric
            let totalVolume = logs.reduce(0.0) { $0 + ($1.weight * 30) } // weight × 30 (3 sets × 10 reps)
            let volumeScore = min(totalVolume / 50000, 50) // Normalize: 50k lbs = 50 points max
            
            // 2. Frequency component: unique training days
            let uniqueDays = Set(logs.map { calendar.startOfDay(for: $0.timestamp) }).count
            let frequencyScore = Double(uniqueDays) * 5 // 5 points per training day
            
            // 3. Exercise variety: different exercises hit different muscle groups = more load
            let uniqueExercises = Set(logs.map { $0.exerciseId }).count
            let varietyScore = Double(uniqueExercises) * 2 // 2 points per unique exercise
            
            // 4. Intensity bonus: higher average weight = more demanding
            let avgWeight = logs.reduce(0.0) { $0 + $1.weight } / Double(logs.count)
            let intensityScore = min(avgWeight / 50, 10) // Normalize: 500lb avg = 10 points max
            
            return volumeScore + frequencyScore + varietyScore + intensityScore
        }
        
        let strengthSevenDayLoad = strengthLoadScore(for: recentLogs)
        let strengthOlderLoad = strengthLoadScore(for: olderLogs) / 3.0
        
        // ========== COMBINED LOAD ==========
        // Weight strength training more heavily since this is a strength training app
        // 60% strength, 40% cardio/HealthKit
        let combinedSevenDayLoad = (strengthSevenDayLoad * 0.6) + (healthKitSevenDayLoad * 0.4)
        let combinedOlderLoad = (strengthOlderLoad * 0.6) + (healthKitOlderLoad * 0.4)
        
        // Current load normalized to 0-100 scale
        let currentLoad = min(combinedSevenDayLoad, 100)
        
        // Trend based on combined data
        let trend: LoadTrend
        if combinedSevenDayLoad > combinedOlderLoad * 1.2 {
            trend = .increasing
        } else if combinedSevenDayLoad < combinedOlderLoad * 0.8 {
            trend = .decreasing
        } else {
            trend = .steady
        }
        
        // ========== STATS ==========
        // HealthKit stats
        let weeklyWorkouts = recentWorkouts.count
        let weeklyMinutes = recentWorkouts.reduce(0) { $0 + $1.duration } / 60
        let weeklyCalories = recentWorkouts.reduce(0) { $0 + ($1.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0) }
        
        // Exercise log stats
        let strengthSessions = Set(recentLogs.map { calendar.startOfDay(for: $0.timestamp) }).count
        let totalVolume = recentLogs.reduce(0.0) { $0 + ($1.weight * 30) } // Approximate tonnage
        let exercisesLogged = recentLogs.count
        
        // Contribution percentage
        let totalRawLoad = strengthSevenDayLoad + healthKitSevenDayLoad
        let strengthContribution = totalRawLoad > 0 ? (strengthSevenDayLoad / totalRawLoad) * 100 : 0
        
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
            strengthLoadContribution: strengthContribution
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
}
