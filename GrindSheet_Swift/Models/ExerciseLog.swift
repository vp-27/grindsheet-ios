import Foundation

struct ExerciseLog: Identifiable, Codable {
    let id: UUID
    let userId: UUID
    let exerciseId: UUID
    let weight: Double
    let timestamp: Date
    let note: String?
    let weightUnit: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case exerciseId = "exercise_id"
        case weight
        case timestamp
        case note
        case weightUnit = "weight_unit"
    }
}
