import Foundation

struct Category: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    let description: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
    }
}
