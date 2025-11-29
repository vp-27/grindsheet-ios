import Foundation
import Supabase

class DataService {
    static let shared = DataService()
    private let client = SupabaseService.shared.client
    
    func fetchCategories() async throws -> [Category] {
        let response: [Category] = try await client
            .from("categories")
            .select()
            .order("name")
            .execute()
            .value
        return response
    }
    
    func fetchExercises() async throws -> [Exercise] {
        let response: [Exercise] = try await client
            .from("exercises")
            .select()
            .order("name")
            .execute()
            .value
        return response
    }
    
    func fetchExerciseLogs(userId: UUID) async throws -> [ExerciseLog] {
        let response: [ExerciseLog] = try await client
            .from("exercise_logs")
            .select()
            .eq("user_id", value: userId)
            .order("timestamp", ascending: false)
            .execute()
            .value
        return response
    }
    
    func addExerciseLog(log: ExerciseLog) async throws {
        // We need to exclude the ID if it's auto-generated, but here we are passing the full object.
        // Usually we send a DTO without ID, but for simplicity let's assume we generate UUID locally or handle it.
        // Actually, Supabase usually generates ID. Let's create a Encodable struct for insertion.
        
        struct InsertLog: Encodable {
            let user_id: UUID
            let exercise_id: UUID
            let weight: Double
            let note: String?
            let weight_unit: String?
        }
        
        let insertData = InsertLog(
            user_id: log.userId,
            exercise_id: log.exerciseId,
            weight: log.weight,
            note: log.note,
            weight_unit: log.weightUnit
        )
        
        try await client
            .from("exercise_logs")
            .insert(insertData)
            .execute()
    }
    
    func deleteExerciseLog(id: UUID) async throws {
        try await client
            .from("exercise_logs")
            .delete()
            .eq("id", value: id)
            .execute()
    }
    
    func addExercise(name: String, categoryId: UUID, description: String?) async throws {
        struct InsertExercise: Encodable {
            let name: String
            let category_id: UUID
            let description: String?
        }
        
        let insertData = InsertExercise(
            name: name,
            category_id: categoryId,
            description: description
        )
        
        try await client
            .from("exercises")
            .insert(insertData)
            .execute()
    }
}
