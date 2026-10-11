import Foundation
import Combine

@MainActor
class AppViewModel: ObservableObject {
    @Published var categories: [Category] = []
    @Published var exercises: [Exercise] = []
    @Published var exerciseLogs: [ExerciseLog] = []
    @Published var shouldExpandHistoryCalendar = false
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
        print("🔍 [AppViewModel.addLog] Called with userId: \(userId), exerciseId: \(exerciseId), weight: \(weight)")
        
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
            print("🔍 [AppViewModel.addLog] Calling dataService.addExerciseLog...")
            try await dataService.addExerciseLog(log: log)
            print("✅ [AppViewModel.addLog] dataService.addExerciseLog succeeded!")
            await fetchLogs(userId: userId) // Refresh logs
            print("✅ [AppViewModel.addLog] Logs refreshed")
        } catch {
            print("❌ [AppViewModel.addLog] ERROR: \(error.localizedDescription)")
            print("❌ [AppViewModel.addLog] Full error: \(error)")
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
    
    func updateLog(id: UUID, userId: UUID, weight: Double, note: String?) async {
        do {
            try await dataService.updateExerciseLog(id: id, weight: weight, note: note)
            await fetchLogs(userId: userId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    
    func addExercise(name: String, categoryId: UUID, description: String?) async {
        do {
            try await dataService.addExercise(name: name, categoryId: categoryId, description: description)
            await fetchData() // Refresh exercises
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
        
        let allLogs = exerciseLogs
            .filter { log in categoryExercises.contains(where: { $0.id == log.exerciseId }) }
            .sorted { $0.timestamp < $1.timestamp }
        
        if allLogs.isEmpty { return [] }
        
        let cutoffDate = getCutoffDate(for: timeframe)
        let filteredLogs = timeframe == .all ? allLogs : allLogs.filter { $0.timestamp >= cutoffDate }
        
        // Get exercise names for all exercises in category
        let exerciseNames = categoryExercises.map { $0.name }
        
        // Group by date (ignoring time) - track max weight per exercise per date
        var logsByDate: [Date: [String: Double]] = [:]
        // Track which exercises were actually logged on each date (not forward-filled)
        var activeExercisesByDate: [Date: Set<String>] = [:]
        
        for log in filteredLogs {
            let date = Calendar.current.startOfDay(for: log.timestamp)
            let exerciseName = getExerciseName(id: log.exerciseId)
            
            if logsByDate[date] == nil {
                logsByDate[date] = [:]
                activeExercisesByDate[date] = []
            }
            
            // Track max weight for this exercise on this date
            let currentMax = logsByDate[date]?[exerciseName] ?? 0
            logsByDate[date]?[exerciseName] = max(currentMax, log.weight)
            
            // Mark this exercise as actually logged on this date
            activeExercisesByDate[date]?.insert(exerciseName)
        }
        
        // If timeframe has a cutoff and there's data before it, backfill from last log before cutoff
        if timeframe != .all {
            for exercise in categoryExercises {
                let exerciseName = exercise.name
                let exerciseLogs = allLogs.filter { $0.exerciseId == exercise.id }
                
                // Find last log before cutoff
                if let lastBeforeCutoff = exerciseLogs.last(where: { $0.timestamp < cutoffDate }) {
                    let syntheticDate = Calendar.current.startOfDay(for: cutoffDate)
                    if logsByDate[syntheticDate] == nil {
                        logsByDate[syntheticDate] = [:]
                        activeExercisesByDate[syntheticDate] = []
                    }
                    // Only add if no value exists for this exercise on this date
                    if logsByDate[syntheticDate]?[exerciseName] == nil {
                        logsByDate[syntheticDate]?[exerciseName] = lastBeforeCutoff.weight
                        // Note: NOT adding to activeExercisesByDate since this is backfilled
                    }
                }
            }
        }
        
        // Convert to sorted array
        var sortedDates = logsByDate.keys.sorted()
        
        // Forward fill: for each date, carry forward missing exercise values from previous date
        for i in sortedDates.indices.dropFirst() {
            let currentDate = sortedDates[i]
            let previousDate = sortedDates[i - 1]
            
            for exerciseName in exerciseNames {
                // If current date has no value but previous date has a value, forward fill
                if logsByDate[currentDate]?[exerciseName] == nil,
                   let previousValue = logsByDate[previousDate]?[exerciseName] {
                    if logsByDate[currentDate] == nil {
                        logsByDate[currentDate] = [:]
                    }
                    logsByDate[currentDate]?[exerciseName] = previousValue
                    // Note: NOT adding to activeExercisesByDate since this is forward-filled
                }
            }
        }
        
        return sortedDates.map { date in
            ProgressChartDataPoint(
                date: date,
                weight: nil,
                percentGain: nil,
                categoryValues: logsByDate[date],
                activeSeriesOnDate: activeExercisesByDate[date]
            )
        }
    }
    
    func getOverallProgressChartData(timeframe: Timeframe) -> [ProgressChartDataPoint] {
        if exerciseLogs.isEmpty { return [] }
        
        let cutoffDate = getCutoffDate(for: timeframe)
        let sortedLogs = exerciseLogs.sorted { $0.timestamp < $1.timestamp }
        
        // 1. Establish starting weights for each exercise (first log EVER for consistent baseline)
        var exerciseStartWeights: [UUID: Double] = [:]
        for log in sortedLogs {
            if exerciseStartWeights[log.exerciseId] == nil {
                exerciseStartWeights[log.exerciseId] = log.weight
            }
        }
        
        // 2. Group logs by date and calculate per-exercise percentage gains per category
        var logsByDate: [Date: [String: [UUID: Double]]] = [:] // Date -> [CategoryName: [ExerciseID: PercentGain]]
        
        for log in sortedLogs {
            guard let exercise = exercises.first(where: { $0.id == log.exerciseId }),
                  let category = categories.first(where: { $0.id == exercise.categoryId }) else { continue }
            
            let date = Calendar.current.startOfDay(for: log.timestamp)
            let categoryName = category.name
            
            // Calculate percentage gain from start weight
            guard let startWeight = exerciseStartWeights[log.exerciseId] else { continue }
            var percentGain: Double = 0
            if startWeight > 0 {
                percentGain = ((log.weight - startWeight) / startWeight) * 100
            } else if startWeight == 0 && log.weight > 0 {
                // Transition from bodyweight to weighted: use weight * 10 as gain
                percentGain = log.weight * 10
            }
            
            if logsByDate[date] == nil {
                logsByDate[date] = [:]
            }
            if logsByDate[date]?[categoryName] == nil {
                logsByDate[date]?[categoryName] = [:]
            }
            
            // Track the percentage gain per exercise (take latest/max per day)
            if let existing = logsByDate[date]?[categoryName]?[log.exerciseId] {
                logsByDate[date]?[categoryName]?[log.exerciseId] = max(existing, percentGain)
            } else {
                logsByDate[date]?[categoryName]?[log.exerciseId] = percentGain
            }
        }
        
        // 3. Convert to result: average percentage gains per category
        let sortedDates = logsByDate.keys.sorted()
        var result: [ProgressChartDataPoint] = []
        
        // Track last known values for forward fill
        var lastCategoryValues: [String: Double] = [:]
        
        for date in sortedDates {
            guard let dayData = logsByDate[date] else { continue }
            var categoryGains: [String: Double] = [:]
            
            for category in categories {
                let categoryName = category.name
                if let exerciseGains = dayData[categoryName] {
                    // Average all exercise percentage gains for this category on this day
                    let gains = Array(exerciseGains.values)
                    if !gains.isEmpty {
                        let avgGain = gains.reduce(0, +) / Double(gains.count)
                        categoryGains[categoryName] = round(avgGain * 100) / 100 // Round to 2 decimal places
                        lastCategoryValues[categoryName] = categoryGains[categoryName]
                    }
                }
                
                // Forward fill: if no data for this category today but had previous value, carry it forward
                if categoryGains[categoryName] == nil, let lastValue = lastCategoryValues[categoryName] {
                    categoryGains[categoryName] = lastValue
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
        
        // 4. Filter by timeframe if needed
        if timeframe != .all {
            result = result.filter { $0.date >= cutoffDate }
            
            // Re-baseline: subtract first point's values to show relative gains from window start
            if let firstPoint = result.first, let firstValues = firstPoint.categoryValues {
                result = result.map { point in
                    guard let values = point.categoryValues else { return point }
                    var adjustedValues: [String: Double] = [:]
                    for (category, value) in values {
                        let baseline = firstValues[category] ?? 0
                        adjustedValues[category] = value - baseline
                    }
                    return ProgressChartDataPoint(
                        date: point.date,
                        weight: nil,
                        percentGain: nil,
                        categoryValues: adjustedValues
                    )
                }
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
