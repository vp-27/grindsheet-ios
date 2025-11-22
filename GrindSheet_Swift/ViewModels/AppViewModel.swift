import Foundation
import Combine

@MainActor
class AppViewModel: ObservableObject {
    @Published var categories: [Category] = []
    @Published var exercises: [Exercise] = []
    @Published var exerciseLogs: [ExerciseLog] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let dataService = DataService.shared
    
    func fetchData() async {
        isLoading = true
        errorMessage = nil
        do {
            async let fetchedCategories = dataService.fetchCategories()
            async let fetchedExercises = dataService.fetchExercises()
            
            self.categories = try await fetchedCategories
            self.exercises = try await fetchedExercises
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
    
    func fetchLogs(userId: UUID) async {
        do {
            self.exerciseLogs = try await dataService.fetchExerciseLogs(userId: userId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    
    func addLog(userId: UUID, exerciseId: UUID, weight: Double, note: String?, weightUnit: String?) async {
        let log = ExerciseLog(
            id: UUID(), // Placeholder, not used in insert
            userId: userId,
            exerciseId: exerciseId,
            weight: weight,
            timestamp: Date(),
            note: note,
            weightUnit: weightUnit
        )
        
        do {
            try await dataService.addExerciseLog(log: log)
            await fetchLogs(userId: userId) // Refresh logs
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    
    func deleteLog(id: UUID, userId: UUID) async {
        do {
            try await dataService.deleteExerciseLog(id: id)
            await fetchLogs(userId: userId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    
    func getExerciseName(id: UUID) -> String {
        return exercises.first(where: { $0.id == id })?.name ?? "Unknown Exercise"
    }
    
    func getCategoryName(id: UUID) -> String {
        return categories.first(where: { $0.id == id })?.name ?? "Unknown Category"
    }
}
