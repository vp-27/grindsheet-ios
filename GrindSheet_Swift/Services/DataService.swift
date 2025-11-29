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
        // Insert struct matching the actual Supabase table schema
        // Note: weight_unit column doesn't exist in the table - we always use lbs
        struct InsertLog: Encodable {
            let user_id: UUID
            let exercise_id: UUID
            let weight: Double
            let note: String?
        }
        
        let insertData = InsertLog(
            user_id: log.userId,
            exercise_id: log.exerciseId,
            weight: log.weight,
            note: log.note
        )
        
        print("🔍 [DataService.addExerciseLog] Inserting log:")
        print("   user_id: \(insertData.user_id)")
        print("   exercise_id: \(insertData.exercise_id)")
        print("   weight: \(insertData.weight)")
        print("   note: \(String(describing: insertData.note))")
        
        do {
            try await client
                .from("exercise_logs")
                .insert(insertData)
                .execute()
            print("✅ [DataService.addExerciseLog] Insert succeeded!")
        } catch {
            print("❌ [DataService.addExerciseLog] Insert FAILED: \(error)")
            throw error
        }
    }
    
    func deleteExerciseLog(id: UUID) async throws {
        try await client
            .from("exercise_logs")
            .delete()
            .eq("id", value: id)
            .execute()
    }
    
    func updateExerciseLog(id: UUID, weight: Double, note: String?) async throws {
        struct UpdateLog: Encodable {
            let weight: Double
            let note: String?
        }
        
        let updateData = UpdateLog(weight: weight, note: note)
        
        try await client
            .from("exercise_logs")
            .update(updateData)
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
