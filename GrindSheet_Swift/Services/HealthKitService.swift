import Foundation
import HealthKit
import Combine

@MainActor
class HealthKitService: ObservableObject {
    static let shared = HealthKitService()
    
    private let healthStore = HKHealthStore()
    
    @Published var isAuthorized = false
    @Published var authorizationError: String?
    
    // MARK: - Authorization
    
    var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }
    
    /// Whether the user has already been through the HealthKit permission sheet for the types we use.
    ///
    /// HealthKit deliberately never reveals whether *read* access was granted, and checking the
    /// workout *write* status (what this used to do) wrongly reported "not connected" for anyone who
    /// allowed reading but declined writing. Instead we ask whether the sheet still needs to be
    /// shown: `.unnecessary` means they've answered, so we can query (denied types return no data).
    func hasRequestedAuthorization() async -> Bool {
        guard isHealthDataAvailable else { return false }
        do {
            let status = try await healthStore.statusForAuthorizationRequest(toShare: writeTypes, read: readTypes)
            return status == .unnecessary
        } catch {
            return false
        }
    }
    
    // Types we want to read from HealthKit
    private var readTypes: Set<HKObjectType> {
        var types = Set<HKObjectType>()
        
        // Quantity types
        if let activeEnergy = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) {
            types.insert(activeEnergy)
        }
        if let basalEnergy = HKQuantityType.quantityType(forIdentifier: .basalEnergyBurned) {
            types.insert(basalEnergy)
        }
        if let heartRate = HKQuantityType.quantityType(forIdentifier: .heartRate) {
            types.insert(heartRate)
        }
        if let restingHeartRate = HKQuantityType.quantityType(forIdentifier: .restingHeartRate) {
            types.insert(restingHeartRate)
        }
        if let steps = HKQuantityType.quantityType(forIdentifier: .stepCount) {
            types.insert(steps)
        }
        if let exerciseTime = HKQuantityType.quantityType(forIdentifier: .appleExerciseTime) {
            types.insert(exerciseTime)
        }
        if let standTime = HKQuantityType.quantityType(forIdentifier: .appleStandTime) {
            types.insert(standTime)
        }
        if let vo2Max = HKQuantityType.quantityType(forIdentifier: .vo2Max) {
            types.insert(vo2Max)
        }
        if let bodyMass = HKQuantityType.quantityType(forIdentifier: .bodyMass) {
            types.insert(bodyMass)
        }
        if let distance = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning) {
            types.insert(distance)
        }
        
        // Category types
        if let sleep = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) {
            types.insert(sleep)
        }
        
        // Workout type
        types.insert(HKObjectType.workoutType())
        
        // Activity Summary
        types.insert(HKObjectType.activitySummaryType())
        
        return types
    }
    
    // Types we want to write to HealthKit
    private var writeTypes: Set<HKSampleType> {
        var types = Set<HKSampleType>()
        
        // We can write workouts (for strength training sessions)
        types.insert(HKObjectType.workoutType())
        
        return types
    }
    
    func requestAuthorization() async throws {
        guard isHealthDataAvailable else {
            throw HealthKitError.notAvailable
        }
        
        try await healthStore.requestAuthorization(toShare: writeTypes, read: readTypes)
        isAuthorized = true
    }
    
    // MARK: - Activity Rings Data
    
    func fetchActivitySummary(for date: Date = Date()) async throws -> HKActivitySummary? {
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day, .era], from: date)
        components.calendar = calendar
        
        let predicate = HKQuery.predicateForActivitySummary(with: components)
        
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKActivitySummaryQuery(predicate: predicate) { _, summaries, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: summaries?.first)
            }
            healthStore.execute(query)
        }
    }
    
    // MARK: - Active Calories
    
    func fetchActiveCalories(for date: Date = Date()) async throws -> Double {
        guard let type = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) else {
            throw HealthKitError.typeNotAvailable
        }
        
        let (start, end) = dayBounds(for: date)
        return try await fetchSum(type: type, start: start, end: end, unit: .kilocalorie())
    }
    
    // MARK: - Steps
    
    func fetchSteps(for date: Date = Date()) async throws -> Double {
        guard let type = HKQuantityType.quantityType(forIdentifier: .stepCount) else {
            throw HealthKitError.typeNotAvailable
        }
        
        let (start, end) = dayBounds(for: date)
        return try await fetchSum(type: type, start: start, end: end, unit: .count())
    }
    
    // MARK: - Exercise Minutes
    
    func fetchExerciseMinutes(for date: Date = Date()) async throws -> Double {
        guard let type = HKQuantityType.quantityType(forIdentifier: .appleExerciseTime) else {
            throw HealthKitError.typeNotAvailable
        }
        
        let (start, end) = dayBounds(for: date)
        return try await fetchSum(type: type, start: start, end: end, unit: .minute())
    }
    
    // MARK: - Stand Hours
    
    func fetchStandHours(for date: Date = Date()) async throws -> Double {
        guard let type = HKQuantityType.quantityType(forIdentifier: .appleStandTime) else {
            throw HealthKitError.typeNotAvailable
        }
        
        let (start, end) = dayBounds(for: date)
        return try await fetchSum(type: type, start: start, end: end, unit: .minute())
    }
    
    // MARK: - Heart Rate
    
    func fetchAverageHeartRate(for date: Date = Date()) async throws -> Double {
        guard let type = HKQuantityType.quantityType(forIdentifier: .heartRate) else {
            throw HealthKitError.typeNotAvailable
        }
        
        let (start, end) = dayBounds(for: date)
        return try await fetchAverage(type: type, start: start, end: end, unit: HKUnit.count().unitDivided(by: .minute()))
    }
    
    func fetchRestingHeartRate() async throws -> Double {
        guard let type = HKQuantityType.quantityType(forIdentifier: .restingHeartRate) else {
            throw HealthKitError.typeNotAvailable
        }
        
        return try await fetchMostRecent(type: type, unit: HKUnit.count().unitDivided(by: .minute()))
    }
    
    // MARK: - Sleep
    
    func fetchSleepHours(for date: Date = Date()) async throws -> Double {
        guard let type = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) else {
            throw HealthKitError.typeNotAvailable
        }
        
        // Get sleep from the night before (typically ends in morning of given date)
        let calendar = Calendar.current
        let endOfDay = calendar.startOfDay(for: date).addingTimeInterval(12 * 3600) // Noon
        let startOfSleep = calendar.date(byAdding: .hour, value: -14, to: endOfDay)!
        
        let predicate = HKQuery.predicateForSamples(withStart: startOfSleep, end: endOfDay, options: .strictStartDate)
        
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                
                var totalSleep: TimeInterval = 0
                for sample in (samples as? [HKCategorySample]) ?? [] {
                    // Only count asleep states (not inBed)
                    if sample.value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue ||
                       sample.value == HKCategoryValueSleepAnalysis.asleepCore.rawValue ||
                       sample.value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue ||
                       sample.value == HKCategoryValueSleepAnalysis.asleepREM.rawValue {
                        totalSleep += sample.endDate.timeIntervalSince(sample.startDate)
                    }
                }
                
                let hours = totalSleep / 3600
                continuation.resume(returning: hours)
            }
            healthStore.execute(query)
        }
    }
    
    // MARK: - Distance
    
    func fetchDistance(for date: Date = Date()) async throws -> Double {
        guard let type = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning) else {
            throw HealthKitError.typeNotAvailable
        }
        
        let (start, end) = dayBounds(for: date)
        return try await fetchSum(type: type, start: start, end: end, unit: .mile())
    }
    
    // MARK: - Workouts
    
    func fetchWorkouts(limit: Int = 10) async throws -> [HKWorkout] {
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: nil,
                limit: limit,
                sortDescriptors: [sortDescriptor]
            ) { _, samples, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            healthStore.execute(query)
        }
    }
    
    func fetchWorkouts(for date: Date) async throws -> [HKWorkout] {
        let (start, end) = dayBounds(for: date)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sortDescriptor]
            ) { _, samples, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            healthStore.execute(query)
        }
    }
    
    // Fetch workouts for the last N days for training load calculation
    func fetchWorkoutsForTrainingLoad(days: Int = 28) async throws -> [HKWorkout] {
        let calendar = Calendar.current
        let endDate = Date()
        let startDate = calendar.date(byAdding: .day, value: -days, to: endDate)!
        
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sortDescriptor]
            ) { _, samples, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            healthStore.execute(query)
        }
    }
    
    // Fetch workouts for the last N days for streak calculation
    // This is separate from training load to allow different time ranges
    func fetchWorkoutsForStreak(days: Int = 365) async throws -> [HKWorkout] {
        let calendar = Calendar.current
        let endDate = Date()
        let startDate = calendar.date(byAdding: .day, value: -days, to: endDate)!
        
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sortDescriptor]
            ) { _, samples, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            healthStore.execute(query)
        }
    }
    
    // MARK: - VO2 Max (Cardio Fitness)
    
    func fetchVO2Max() async throws -> Double {
        guard let type = HKQuantityType.quantityType(forIdentifier: .vo2Max) else {
            throw HealthKitError.typeNotAvailable
        }
        
        return try await fetchMostRecent(type: type, unit: HKUnit(from: "ml/kg*min"))
    }
    
    // MARK: - Body Mass
    
    func fetchBodyMass() async throws -> Double {
        guard let type = HKQuantityType.quantityType(forIdentifier: .bodyMass) else {
            throw HealthKitError.typeNotAvailable
        }
        
        return try await fetchMostRecent(type: type, unit: .pound())
    }
    
    // MARK: - Write Workout
    
    func saveStrengthWorkout(
        duration: TimeInterval,
        calories: Double,
        startDate: Date,
        endDate: Date
    ) async throws {
        let workout = HKWorkout(
            activityType: .traditionalStrengthTraining,
            start: startDate,
            end: endDate,
            duration: duration,
            totalEnergyBurned: HKQuantity(unit: .kilocalorie(), doubleValue: calories),
            totalDistance: nil,
            metadata: [
                HKMetadataKeyWorkoutBrandName: "GrindSheet"
            ]
        )
        
        try await healthStore.save(workout)
    }
    
    // MARK: - Helper Methods
    
    private func dayBounds(for date: Date) -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        return (start, end)
    }
    
    private func fetchSum(type: HKQuantityType, start: Date, end: Date, unit: HKUnit) async throws -> Double {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, result, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                let value = result?.sumQuantity()?.doubleValue(for: unit) ?? 0
                continuation.resume(returning: value)
            }
            healthStore.execute(query)
        }
    }
    
    private func fetchAverage(type: HKQuantityType, start: Date, end: Date, unit: HKUnit) async throws -> Double {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .discreteAverage) { _, result, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                let value = result?.averageQuantity()?.doubleValue(for: unit) ?? 0
                continuation.resume(returning: value)
            }
            healthStore.execute(query)
        }
    }
    
    private func fetchMostRecent(type: HKQuantityType, unit: HKUnit) async throws -> Double {
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: nil,
                limit: 1,
                sortDescriptors: [sortDescriptor]
            ) { _, samples, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let sample = samples?.first as? HKQuantitySample else {
                    continuation.resume(returning: 0)
                    return
                }
                let value = sample.quantity.doubleValue(for: unit)
                continuation.resume(returning: value)
            }
            healthStore.execute(query)
        }
    }
}

// MARK: - Errors

enum HealthKitError: LocalizedError {
    case notAvailable
    case typeNotAvailable
    case authorizationDenied
    
    var errorDescription: String? {
        switch self {
        case .notAvailable:
            return "HealthKit is not available on this device"
        case .typeNotAvailable:
            return "The requested health data type is not available"
        case .authorizationDenied:
            return "Authorization to access health data was denied"
        }
    }
}
