import Foundation
import os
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
        let insertData = InsertLog(
            user_id: log.userId,
            exercise_id: log.exerciseId,
            weight: log.weight,
            note: log.note,
            sets: log.sets,
            reps: log.reps
        )
        
        do {
            try await client
                .from("exercise_logs")
                .insert(insertData)
                .execute()
        } catch {
            Log.data.error("Insert exercise log failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }
    
    /// Inserts several logs in one request, so an import either saves completely or not at all.
    func addExerciseLogs(logs: [ExerciseLog]) async throws {
        guard !logs.isEmpty else { return }
        
        let rows = logs.map {
            InsertLog(user_id: $0.userId, exercise_id: $0.exerciseId, weight: $0.weight,
                      note: $0.note, sets: $0.sets, reps: $0.reps)
        }
        do {
            try await client
                .from("exercise_logs")
                .insert(rows)
                .execute()
        } catch {
            Log.data.error("Batch insert failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }
    
    func deleteExerciseLog(id: UUID, userId: UUID) async throws {
        try await client
            .from("exercise_logs")
            .delete()
            .eq("id", value: id)
            .eq("user_id", value: userId)
            .execute()
    }
    
    func updateExerciseLog(id: UUID, userId: UUID, weight: Double, note: String?, sets: Int?, reps: Int?, updatesSetsReps: Bool) async throws {
        let updateData = UpdateLog(weight: weight, note: note, sets: sets, reps: reps, updatesSetsReps: updatesSetsReps)
        
        try await client
            .from("exercise_logs")
            .update(updateData)
            .eq("id", value: id)
            .eq("user_id", value: userId)
            .execute()
    }
    
    /// Insert payload. `sets`/`reps` are left out of the request when nil, so logging without
    /// them works even before the optional columns exist in the database.
    private struct InsertLog: Encodable {
        let user_id: UUID
        let exercise_id: UUID
        let weight: Double
        let note: String?
        let sets: Int?
        let reps: Int?
    }

    /// Update payload. Sets/reps are sent only when they changed (null clears them), so editing
    /// a weight never touches columns that may not exist yet.
    private struct UpdateLog: Encodable {
        let weight: Double
        let note: String?
        let sets: Int?
        let reps: Int?
        let updatesSetsReps: Bool

        enum CodingKeys: String, CodingKey { case weight, note, sets, reps }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(weight, forKey: .weight)
            try container.encodeIfPresent(note, forKey: .note)
            if updatesSetsReps {
                try container.encode(sets, forKey: .sets)        // null clears
                try container.encode(reps, forKey: .reps)
            }
        }
    }

    func addExercise(name: String, categoryId: UUID, description: String?) async throws -> Exercise {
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
        
        return try await client
            .from("exercises")
            .insert(insertData)
            .select()
            .single()
            .execute()
            .value
    }
}
