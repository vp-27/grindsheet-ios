import Foundation

nonisolated struct Exercise: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    let categoryId: UUID
    let description: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case categoryId = "category_id"
        case description
    }
}
