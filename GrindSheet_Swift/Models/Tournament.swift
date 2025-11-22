import Foundation

struct Tournament: Identifiable, Codable {
    let id: UUID
    let name: String
    let status: String
    let type: String
    let description: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case status
        case type
        case description
    }
}

struct TournamentParticipant: Identifiable, Codable {
    let userId: UUID
    let user: UserProfile? // Optional in case profile fetch fails, or we can make it non-optional if we ensure it exists
    let totalPoints: Int
    let rank: Int
    
    var id: UUID { userId }
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case user
        case totalPoints = "total_points"
        case rank
    }
}
