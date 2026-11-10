import Foundation
import os
import HealthKit
import Combine

/// Apple Health workouts for History and the streak, plus the Training Load built from
/// them and from the user's logs.
@MainActor
class HealthViewModel: ObservableObject {
    private let healthService = HealthKitService.shared
    
    // MARK: - Published State
    @Published var isAuthorized = false
    @Published var errorMessage: String?
    
    /// Workouts from the past year, newest first.
    @Published var recentWorkouts: [WorkoutSummary] = []
    /// Start-of-day dates with an Apple Health workout (for the streak and calendar).
    @Published var workoutDatesForStreak: Set<Date> = []
    /// Works without Apple Health (logs only); connecting it adds cardio and watch workouts.
    @Published var trainingLoad: TrainingLoadData = .empty

    private var healthKitWorkouts: [HKWorkout] = []
    private var exerciseLogs: [ExerciseLog] = []
    
    /// Persisted device-level switch; true once the user has connected Apple Health.
    @Published var isHealthEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isHealthEnabled, forKey: "healthKitEnabled")
            if isHealthEnabled && !isAuthorized {
                Task { await requestAuthorization() }
            }
        }
    }
    
    // MARK: - Initialization
    
    init() {
        self.isHealthEnabled = UserDefaults.standard.bool(forKey: "healthKitEnabled")
        
        // Start from the last known answer so the UI doesn't flicker, then confirm with HealthKit
        self.isAuthorized = UserDefaults.standard.bool(forKey: Self.authRequestedKey)
        Task { await refreshAuthorizationStatus() }
    }
    
    /// Clears fetched data on sign-out (the connection preference is device-level and is kept).
    func reset() {
        recentWorkouts = []
        workoutDatesForStreak = []
        healthKitWorkouts = []
        exerciseLogs = []
        trainingLoad = .empty
    }
    
    // MARK: - Authorization
    
    private static let authRequestedKey = "healthKitAuthorizationRequested"
    
    /// Re-checks with HealthKit whether the permission sheet has already been answered.
    func refreshAuthorizationStatus() async {
        let requested = await healthService.hasRequestedAuthorization()
        isAuthorized = requested
        UserDefaults.standard.set(requested, forKey: Self.authRequestedKey)
        if isHealthEnabled && requested {
            await fetchWorkouts()
        }
    }
    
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
            UserDefaults.standard.set(true, forKey: Self.authRequestedKey)
            isHealthEnabled = true
            await fetchWorkouts()
        } catch {
            errorMessage = error.localizedDescription
            isAuthorized = false
        }
    }
    
    // MARK: - Data Fetching
    
    /// Loads the past year of workouts once and derives both the list and the streak dates.
    func fetchWorkouts() async {
        guard isHealthEnabled && isAuthorized else { return }
        
        do {
            let workouts = try await healthService.fetchWorkouts(days: 365)
            let calendar = Calendar.current
            recentWorkouts = workouts.map { WorkoutSummary(from: $0) }
            workoutDatesForStreak = Set(workouts.map { calendar.startOfDay(for: $0.startDate) })
            healthKitWorkouts = workouts
            recalculateTrainingLoad()
        } catch {
            Log.health.error("Error fetching workouts: \(error.localizedDescription, privacy: .public)")
        }
    }
    
    // MARK: - Training Load
    
    /// Call whenever the user's logs change so the load reflects what they just logged.
    func updateExerciseLogs(_ logs: [ExerciseLog]) {
        exerciseLogs = logs
        recalculateTrainingLoad()
    }
    
    private func recalculateTrainingLoad() {
        trainingLoad = TrainingLoadData.calculate(from: healthKitWorkouts, exerciseLogs: exerciseLogs)
    }
}
