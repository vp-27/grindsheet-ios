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
    // MARK: - Progress Calculation
    
    enum Timeframe: String, CaseIterable {
        case twoWeeks = "2W"
        case oneMonth = "1M"
        case all = "ALL"
    }
    
    func calculateProgress(for exerciseId: UUID) -> Progress? {
        guard let exercise = exercises.first(where: { $0.id == exerciseId }) else { return nil }
        
        let logs = exerciseLogs
            .filter { $0.exerciseId == exerciseId }
            .sorted { $0.timestamp > $1.timestamp }
        
        guard let mostRecentLog = logs.first else {
            return Progress(
                exercise: exercise,
                currentWeight: 0,
                previousWeight: nil,
                startingWeight: nil,
                personalRecord: 0,
                percentGainFromPrevious: nil,
                percentGainFromStart: nil,
                weightUnit: "lbs"
            )
        }
        
        let currentWeight = mostRecentLog.weight
        
        let previousWeight = logs.count > 1 ? logs[1].weight : nil
        let startingWeight = logs.last?.weight
        let personalRecord = logs.map { $0.weight }.max() ?? 0
        
        var percentGainFromPrevious: Double?
        if let prev = previousWeight {
            if prev > 0 {
                percentGainFromPrevious = ((currentWeight - prev) / prev) * 100
            } else if prev == 0 && currentWeight > 0 {
                percentGainFromPrevious = currentWeight * 10
            } else {
                percentGainFromPrevious = 0
            }
        }
        
        var percentGainFromStart: Double?
        if let start = startingWeight {
            if start > 0 {
                percentGainFromStart = ((currentWeight - start) / start) * 100
            } else if start == 0 && currentWeight > 0 {
                percentGainFromStart = currentWeight * 10
            } else {
                percentGainFromStart = 0
            }
        }
        
        return Progress(
            exercise: exercise,
            currentWeight: currentWeight,
            previousWeight: previousWeight,
            startingWeight: startingWeight,
            personalRecord: personalRecord,
            percentGainFromPrevious: percentGainFromPrevious,
            percentGainFromStart: percentGainFromStart,
            weightUnit: "lbs"
        )
    }
    

    
    func getProgressChartData(for exerciseId: UUID, timeframe: Timeframe) -> [ProgressChartDataPoint] {
        let logs = exerciseLogs
            .filter { $0.exerciseId == exerciseId }
            .sorted { $0.timestamp < $1.timestamp }
        
        if logs.isEmpty { return [] }
        
        let cutoffDate = getCutoffDate(for: timeframe)
        
        // Filter logs by timeframe
        let filteredLogs = timeframe == .all ? logs : logs.filter { $0.timestamp >= cutoffDate }
        
        // Backfill logic
        var finalLogs = filteredLogs
        if timeframe != .all, let firstLog = filteredLogs.first, firstLog.timestamp > cutoffDate {
            // Find last log before cutoff
            if let lastBefore = logs.last(where: { $0.timestamp < cutoffDate }) {
                // Create synthetic log at cutoff
                let syntheticLog = ExerciseLog(
                    id: UUID(),
                    userId: lastBefore.userId,
                    exerciseId: lastBefore.exerciseId,
                    weight: lastBefore.weight,
                    timestamp: cutoffDate,
                    note: "Backfill",
                    weightUnit: lastBefore.weightUnit
                )
                finalLogs.insert(syntheticLog, at: 0)
            }
        }
        
        guard let startingWeight = finalLogs.first?.weight else { return [] }
        
        return finalLogs.map { log in
            var percentGain: Double = 0
            if startingWeight > 0 {
                percentGain = ((log.weight - startingWeight) / startingWeight) * 100
            } else if startingWeight == 0 && log.weight > 0 {
                percentGain = log.weight * 10
            }
            
            return ProgressChartDataPoint(
                date: log.timestamp,
                weight: log.weight,
                percentGain: percentGain,
                categoryValues: nil
            )
        }
    }
    
    func getCategoryProgressChartData(categoryId: UUID, timeframe: Timeframe) -> [ProgressChartDataPoint] {
        let categoryExercises = exercises.filter { $0.categoryId == categoryId }
        if categoryExercises.isEmpty { return [] }
        
        let logs = exerciseLogs
            .filter { log in categoryExercises.contains(where: { $0.id == log.exerciseId }) }
            .sorted { $0.timestamp < $1.timestamp }
        
        if logs.isEmpty { return [] }
        
        let cutoffDate = getCutoffDate(for: timeframe)
        let filteredLogs = timeframe == .all ? logs : logs.filter { $0.timestamp >= cutoffDate }
        
        // Group by date (ignoring time)
        var logsByDate: [Date: [String: Double]] = [:]
        
        for log in filteredLogs {
            let date = Calendar.current.startOfDay(for: log.timestamp)
            let exerciseName = getExerciseName(id: log.exerciseId)
            
            if logsByDate[date] == nil {
                logsByDate[date] = [:]
            }
            
            // Track max weight for this exercise on this date
            let currentMax = logsByDate[date]?[exerciseName] ?? 0
            logsByDate[date]?[exerciseName] = max(currentMax, log.weight)
        }
        
        // Convert to sorted array
        let sortedDates = logsByDate.keys.sorted()
        
        // Forward fill logic could be added here if needed, but for now let's return raw points
        
        return sortedDates.map { date in
            ProgressChartDataPoint(
                date: date,
                weight: nil,
                percentGain: nil,
                categoryValues: logsByDate[date]
            )
        }
    }
    
    func getOverallProgressChartData(timeframe: Timeframe) -> [ProgressChartDataPoint] {
        let cutoffDate = getCutoffDate(for: timeframe)
        let filteredLogs = timeframe == .all ? exerciseLogs : exerciseLogs.filter { $0.timestamp >= cutoffDate }
        
        if filteredLogs.isEmpty { return [] }
        
        // 1. Establish starting weights for each exercise (first log ever, or first in timeframe?)
        // PWA uses first log EVER for baseline, unless window is specific.
        // Let's use first log in filtered set for simplicity of "gain over this period"
        
        var exerciseStartWeights: [UUID: Double] = [:]
        for log in filteredLogs.sorted(by: { $0.timestamp < $1.timestamp }) {
            if exerciseStartWeights[log.exerciseId] == nil {
                exerciseStartWeights[log.exerciseId] = log.weight
            }
        }
        
        // 2. Group logs by date
        var logsByDate: [Date: [UUID: Double]] = [:] // Date -> [ExerciseID: PercentGain]
        
        for log in filteredLogs.sorted(by: { $0.timestamp < $1.timestamp }) {
            let date = Calendar.current.startOfDay(for: log.timestamp)
            if logsByDate[date] == nil { logsByDate[date] = [:] }
            
            if let startWeight = exerciseStartWeights[log.exerciseId], startWeight > 0 {
                let percentGain = ((log.weight - startWeight) / startWeight) * 100
                logsByDate[date]?[log.exerciseId] = percentGain
            }
        }
        
        // 3. Aggregate per category
        let sortedDates = logsByDate.keys.sorted()
        var result: [ProgressChartDataPoint] = []
        
        for date in sortedDates {
            guard let dayGains = logsByDate[date] else { continue }
            var categoryGains: [String: Double] = [:]
            
            for category in categories {
                let categoryExerciseIds = exercises.filter { $0.categoryId == category.id }.map { $0.id }
                let gains = dayGains.filter { categoryExerciseIds.contains($0.key) }.map { $0.value }
                
                if !gains.isEmpty {
                    let avgGain = gains.reduce(0, +) / Double(gains.count)
                    categoryGains[category.name] = avgGain
                }
            }
            
            if !categoryGains.isEmpty {
                result.append(ProgressChartDataPoint(
                    date: date,
                    weight: nil,
                    percentGain: nil,
                    categoryValues: categoryGains
                ))
            }
        }
        
        return result
    }
    
    func getExerciseProgressChartData(exerciseId: UUID, timeframe: Timeframe) -> [ProgressChartDataPoint] {
        let logs = exerciseLogs
            .filter { $0.exerciseId == exerciseId }
            .sorted { $0.timestamp < $1.timestamp }
        
        if logs.isEmpty { return [] }
        
        let cutoffDate = getCutoffDate(for: timeframe)
        let filteredLogs = timeframe == .all ? logs : logs.filter { $0.timestamp >= cutoffDate }
        
        // Group by date, take max weight
        var logsByDate: [Date: Double] = [:]
        
        for log in filteredLogs {
            let date = Calendar.current.startOfDay(for: log.timestamp)
            let currentMax = logsByDate[date] ?? 0
            logsByDate[date] = max(currentMax, log.weight)
        }
        
        let sortedDates = logsByDate.keys.sorted()
        
        return sortedDates.map { date in
            ProgressChartDataPoint(
                date: date,
                weight: logsByDate[date],
                percentGain: nil,
                categoryValues: nil
            )
        }
    }
    
    struct PersonalRecord: Identifiable {
        let id = UUID()
        let exerciseName: String
        let weight: Double
        let date: Date
    }
    
    func getPersonalRecords() -> [PersonalRecord] {
        var prs: [PersonalRecord] = []
        
        for exercise in exercises {
            let logs = exerciseLogs.filter { $0.exerciseId == exercise.id }
            if let maxLog = logs.max(by: { $0.weight < $1.weight }) {
                prs.append(PersonalRecord(
                    exerciseName: exercise.name,
                    weight: maxLog.weight,
                    date: maxLog.timestamp
                ))
            }
        }
        
        return prs.sorted { $0.weight > $1.weight } // Sort by weight for now, or maybe date?
    }
    
    // Helper for cutoff date
    func getCutoffDate(for timeframe: Timeframe) -> Date {
        let now = Date()
        switch timeframe {
        case .twoWeeks:
            return Calendar.current.date(byAdding: .day, value: -14, to: now) ?? now
        case .oneMonth:
            return Calendar.current.date(byAdding: .month, value: -1, to: now) ?? now
        case .all:
            return Date.distantPast
        }
    }
}
