import Foundation
import HealthKit
import Combine

@MainActor
class HealthViewModel: ObservableObject {
    private let healthService = HealthKitService.shared
    
    // MARK: - Published State
    @Published var isAuthorized = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    // Health Data
    @Published var activityRings: ActivityRingsData = .empty
    @Published var todayMetrics: TodayHealthMetrics = .empty
    @Published var trainingLoad: TrainingLoadData = .empty
    @Published var recentWorkouts: [WorkoutSummary] = []
    @Published var todayWorkouts: [WorkoutSummary] = []
    @Published var workoutDatesForStreak: Set<Date> = []  // Dates with HealthKit workouts (for streak calculation)
    
    // User preferences (persisted)
    @Published var isHealthEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isHealthEnabled, forKey: "healthKitEnabled")
            if isHealthEnabled && !isAuthorized {
                Task { await requestAuthorization() }
            }
        }
    }
    
    @Published var showTrainingLoad: Bool {
        didSet {
            UserDefaults.standard.set(showTrainingLoad, forKey: "showTrainingLoad")
        }
    }
    
    @Published var showActivityRings: Bool {
        didSet {
            UserDefaults.standard.set(showActivityRings, forKey: "showActivityRings")
        }
    }
    
    // MARK: - Initialization
    
    init() {
        self.isHealthEnabled = UserDefaults.standard.bool(forKey: "healthKitEnabled")
        self.showTrainingLoad = UserDefaults.standard.object(forKey: "showTrainingLoad") as? Bool ?? true
        self.showActivityRings = UserDefaults.standard.object(forKey: "showActivityRings") as? Bool ?? true
        
        // Check actual authorization status from HealthKit (persists across app restarts)
        self.isAuthorized = healthService.checkAuthorizationStatus()
        
        // If we were previously enabled and are authorized, fetch data
        if isHealthEnabled && isAuthorized {
            Task {
                await fetchAllHealthData()
            }
        }
    }
    
    // MARK: - Authorization
    
    var isHealthDataAvailable: Bool {
        healthService.isHealthDataAvailable
    }
    
    func requestAuthorization() async {
        guard isHealthDataAvailable else {
            errorMessage = "Health data is not available on this device"
            return
        }
        
        do {
            try await healthService.requestAuthorization()
            isAuthorized = true
            isHealthEnabled = true
            // Fetch data after authorization
            await fetchAllHealthData()
        } catch {
            errorMessage = error.localizedDescription
            isAuthorized = false
        }
    }
    
    // MARK: - Data Fetching
    
    func fetchAllHealthData() async {
        guard isHealthEnabled && isAuthorized else { return }
        
        isLoading = true
        errorMessage = nil
        
        // Fetch all data concurrently
        async let rings = fetchActivityRings()
        async let metrics = fetchTodayMetrics()
        async let load = fetchTrainingLoad()
        async let workouts = fetchRecentWorkouts()
        async let todayW = fetchTodayWorkouts()
        async let streakDates = fetchWorkoutDatesForStreak()
        
        _ = await (rings, metrics, load, workouts, todayW, streakDates)
        
        isLoading = false
    }
    
    func fetchActivityRings() async {
        do {
            if let summary = try await healthService.fetchActivitySummary() {
                activityRings = ActivityRingsData(from: summary)
            } else {
                // Fallback: construct from individual queries
                let calories = try await healthService.fetchActiveCalories()
                let exercise = try await healthService.fetchExerciseMinutes()
                let stand = try await healthService.fetchStandHours()
                
                activityRings = ActivityRingsData(
                    moveCalories: calories,
                    moveGoal: 500, // Default goal
                    exerciseMinutes: exercise,
                    exerciseGoal: 30,
                    standHours: stand / 60, // Convert minutes to hours
                    standGoal: 12
                )
            }
        } catch {
            print("Error fetching activity rings: \(error)")
        }
    }
    
    func fetchTodayMetrics() async {
        var metrics = TodayHealthMetrics()
        
        do {
            metrics.activeCalories = try await healthService.fetchActiveCalories()
        } catch {
            print("Error fetching calories: \(error)")
        }
        
        do {
            metrics.steps = try await healthService.fetchSteps()
        } catch {
            print("Error fetching steps: \(error)")
        }
        
        do {
            metrics.exerciseMinutes = try await healthService.fetchExerciseMinutes()
        } catch {
            print("Error fetching exercise: \(error)")
        }
        
        do {
            metrics.heartRate = try await healthService.fetchAverageHeartRate()
        } catch {
            print("Error fetching heart rate: \(error)")
        }
        
        do {
            metrics.restingHeartRate = try await healthService.fetchRestingHeartRate()
        } catch {
            print("Error fetching resting HR: \(error)")
        }
        
        do {
            metrics.sleepHours = try await healthService.fetchSleepHours()
        } catch {
            print("Error fetching sleep: \(error)")
        }
        
        do {
            metrics.distance = try await healthService.fetchDistance()
        } catch {
            print("Error fetching distance: \(error)")
        }
        
        todayMetrics = metrics
    }
    
    // Store exercise logs for training load calculation
    private var exerciseLogsForLoad: [ExerciseLog] = []
    
    /// Update exercise logs for training load calculation
    /// Call this whenever exercise logs are refreshed
    func updateExerciseLogs(_ logs: [ExerciseLog]) {
        self.exerciseLogsForLoad = logs
        // Recalculate training load with new logs
        Task {
            await fetchTrainingLoad()
        }
    }
    
    func fetchTrainingLoad() async {
        do {
            let workouts = try await healthService.fetchWorkoutsForTrainingLoad()
            trainingLoad = TrainingLoadData.calculate(from: workouts, exerciseLogs: exerciseLogsForLoad)
        } catch {
            print("Error fetching training load: \(error)")
            // Even if HealthKit fails, calculate from exercise logs only
            trainingLoad = TrainingLoadData.calculate(from: [], exerciseLogs: exerciseLogsForLoad)
        }
    }
    
    func fetchRecentWorkouts() async {
        do {
            // Fetch past year's workouts so they sync perfectly with the streak calendar
            let workouts = try await healthService.fetchWorkoutsForStreak(days: 365)
            recentWorkouts = workouts.map { WorkoutSummary(from: $0) }
        } catch {
            print("Error fetching workouts: \(error)")
        }
    }
    
    func fetchTodayWorkouts() async {
        do {
            let workouts = try await healthService.fetchWorkouts(for: Date())
            todayWorkouts = workouts.map { WorkoutSummary(from: $0) }
        } catch {
            print("Error fetching today's workouts: \(error)")
        }
    }
    
    /// Fetch workout dates from the past year for streak calculation
    /// This includes all HealthKit workouts (Apple Watch, third-party apps, etc.)
    func fetchWorkoutDatesForStreak() async {
        do {
            let workouts = try await healthService.fetchWorkoutsForStreak(days: 365)
            let calendar = Calendar.current
            // Convert workout dates to start of day for consistent comparison
            let dates = Set(workouts.map { calendar.startOfDay(for: $0.startDate) })
            workoutDatesForStreak = dates
        } catch {
            print("Error fetching workout dates for streak: \(error)")
        }
    }
    
    // MARK: - Write Data
    
    func saveStrengthWorkout(duration: TimeInterval, estimatedCalories: Double) async {
        guard isAuthorized else { return }
        
        let endDate = Date()
        let startDate = endDate.addingTimeInterval(-duration)
        
        do {
            try await healthService.saveStrengthWorkout(
                duration: duration,
                calories: estimatedCalories,
                startDate: startDate,
                endDate: endDate
            )
            // Refresh workouts
            await fetchTodayWorkouts()
            await fetchTrainingLoad()
        } catch {
            errorMessage = "Failed to save workout: \(error.localizedDescription)"
        }
    }
    
    // MARK: - Computed Properties
    
    var hasAnyData: Bool {
        todayMetrics.activeCalories > 0 ||
        todayMetrics.steps > 0 ||
        activityRings.moveCalories > 0
    }
    
    var formattedSleep: String {
        let hours = Int(todayMetrics.sleepHours)
        let minutes = Int((todayMetrics.sleepHours - Double(hours)) * 60)
        return "\(hours)h \(minutes)m"
    }
}
