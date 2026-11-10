import Foundation
import HealthKit

/// Read-only access to the user's Apple Health workouts. GrindSheet uses them for the
/// History tab and to count watch/Fitness workouts toward the streak; it never writes.
@MainActor
final class HealthKitService {
    static let shared = HealthKitService()
    
    private let healthStore = HKHealthStore()
    private let readTypes: Set<HKObjectType> = [HKObjectType.workoutType()]
    
    var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }
    
    /// Whether the user has already been through the HealthKit permission sheet.
    ///
    /// HealthKit deliberately never reveals whether *read* access was granted. Instead we ask
    /// whether the sheet still needs to be shown: `.unnecessary` means they've answered, so we
    /// can query (a denied type simply returns no data).
    func hasRequestedAuthorization() async -> Bool {
        guard isHealthDataAvailable else { return false }
        do {
            let status = try await healthStore.statusForAuthorizationRequest(toShare: [], read: readTypes)
            return status == .unnecessary
        } catch {
            return false
        }
    }
    
    func requestAuthorization() async throws {
        guard isHealthDataAvailable else {
            throw HealthKitError.notAvailable
        }
        try await healthStore.requestAuthorization(toShare: [], read: readTypes)
    }
    
    /// All workouts from the last `days` days, newest first.
    func fetchWorkouts(days: Int = 365) async throws -> [HKWorkout] {
        let endDate = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -days, to: endDate)!
        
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
}

enum HealthKitError: LocalizedError {
    case notAvailable
    
    var errorDescription: String? {
        switch self {
        case .notAvailable:
            return "HealthKit is not available on this device"
        }
    }
}
