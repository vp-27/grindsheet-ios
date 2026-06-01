import Foundation

struct UserProfile: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    let username: String
    let avatarUrl: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case username
        case avatarUrl = "avatar_url"
    }
}
