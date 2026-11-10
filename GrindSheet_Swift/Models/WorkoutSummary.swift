import Foundation
import HealthKit
import SwiftUI

/// A workout imported from Apple Health (Apple Watch, Fitness, third-party apps).
struct WorkoutSummary: Identifiable {
    let id: UUID
    let activityType: HKWorkoutActivityType
    let startDate: Date
    let endDate: Date
    let duration: TimeInterval
    let calories: Double
    /// Meters, when the workout recorded a distance.
    let distance: Double?
    
    init(from workout: HKWorkout) {
        self.id = workout.uuid
        self.activityType = workout.workoutActivityType
        self.startDate = workout.startDate
        self.endDate = workout.endDate
        self.duration = workout.duration
        self.calories = workout.activeKilocalories
        self.distance = workout.totalDistance?.doubleValue(for: .meter())
    }
    
    /// Counted as strength by Training Load (orange); everything else is cardio (green).
    var isStrength: Bool { TrainingLoadData.strengthWorkoutTypes.contains(activityType) }
    
    var tint: Color { isStrength ? .brandColor : .healthWorkout }
    
    var durationFormatted: String {
        let minutes = Int(duration / 60)
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        
        if hours > 0 {
            return "\(hours)h \(remainingMinutes)m"
        }
        return "\(minutes)m"
    }
    
    var distanceFormatted: String? {
        guard let meters = distance, meters > 0 else { return nil }
        let km = meters / 1000
        return km >= 1 ? String(format: "%.1f km", km) : "\(Int(meters)) m"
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
}

extension HKWorkout {
    /// Active energy for the workout, in kilocalories.
    ///
    /// Uses the statistics HealthKit builds from the workout's samples (what Apple Watch and current
    /// apps write). Older workouts saved with just a stored total have no statistics, so those fall
    /// back to the stored total. That one deprecated read is deliberate: dropping it would zero out
    /// the calories (and change the training load) for those workouts.
    var activeKilocalories: Double {
        if let energy = statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity() {
            return energy.doubleValue(for: .kilocalorie())
        }
        return totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0
    }
}
