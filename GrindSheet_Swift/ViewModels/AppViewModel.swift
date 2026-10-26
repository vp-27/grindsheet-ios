import Foundation
import SwiftUI
import Combine

@MainActor
class AppViewModel: ObservableObject {
    @Published var categories: [Category] = [] {
        didSet {
            rebuildLookups()
            dataRevision += 1
        }
    }
    @Published var exercises: [Exercise] = [] {
        didSet {
            rebuildLookups()
            rebuildProgressItems()
            dataRevision += 1
        }
    }
    @Published var exerciseLogs: [ExerciseLog] = [] {
        didSet {
            rebuildLogIndex()
            rebuildProgressItems()
            dataRevision += 1
        }
    }
    @Published var shouldExpandHistoryCalendar = false
    /// Display unit for weights. Data is always stored in lbs; this only changes what is shown/typed.
    @Published var weightUnit: WeightUnit = WeightUnit(
        rawValue: UserDefaults.standard.string(forKey: WeightUnit.storageKey) ?? ""
    ) ?? .lbs {
        didSet {
            UserDefaults.standard.set(weightUnit.rawValue, forKey: WeightUnit.storageKey)
            dataRevision += 1   // chart series are built in the display unit, so refresh them
        }
    }
    @Published var isLoading = false
    /// Last error from a data operation. Callers that start an action should check the
    /// returned success flag and surface this message (see `View.errorAlert`).
    @Published var errorMessage: String?
    
    // MARK: - Derived data (rebuilt only when the source arrays change)
    // These are intentionally not @Published: they always change together with a
    // published source array, so views already re-render with the new values.
    private(set) var exerciseById: [UUID: Exercise] = [:]
    private(set) var categoryById: [UUID: Category] = [:]
    /// Logs grouped per exercise, newest first.
    private(set) var logsByExercise: [UUID: [ExerciseLog]] = [:]
    /// Start-of-day dates on which at least one strength log exists.
    private(set) var logDays: Set<Date> = []
    /// One summary row per exercise that has logs, most recently trained first.
    private(set) var progressItems: [ExerciseProgressItem] = []
    private(set) var progressItemById: [UUID: ExerciseProgressItem] = [:]
    /// Bumped whenever categories, exercises or logs change. Views `onChange` this to
    /// refresh cached derived state (charts, training load) without diffing arrays.
    private(set) var dataRevision = 0
    
    private let dataService = DataService.shared
    
    // MARK: - Derived data builders
    
    private func rebuildLookups() {
        exerciseById = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        categoryById = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }
    
    private func rebuildLogIndex() {
        let calendar = Calendar.current
        logsByExercise = Dictionary(grouping: exerciseLogs, by: \.exerciseId)
            .mapValues { $0.sorted { $0.timestamp > $1.timestamp } }
        logDays = Set(exerciseLogs.map { calendar.startOfDay(for: $0.timestamp) })
    }
    
    private func rebuildProgressItems() {
        var items: [ExerciseProgressItem] = []
        
        for exercise in exercises {
            guard let logs = logsByExercise[exercise.id], let lastLog = logs.first,
                  let progress = calculateProgress(for: exercise.id) else { continue }
            
            let isPR = progress.currentWeight == progress.personalRecord &&
                       progress.previousWeight != nil &&
                       progress.currentWeight > (progress.previousWeight ?? 0)
            
            items.append(ExerciseProgressItem(
                exercise: exercise,
                currentWeight: progress.currentWeight,
                percentGain: progress.percentGainFromPrevious,
                isPR: isPR,
                lastLogTimestamp: lastLog.timestamp,
                miniChartData: logs.prefix(5).reversed().map { $0.weight }
            ))
        }
        
        progressItems = items.sorted { $0.lastLogTimestamp > $1.lastLogTimestamp }
        progressItemById = Dictionary(uniqueKeysWithValues: items.map { ($0.exercise.id, $0) })
    }
    
    /// Clears all user data (call on sign-out so the next account never sees stale data).
    func reset() {
        categories = []
        exercises = []
        exerciseLogs = []
        errorMessage = nil
        shouldExpandHistoryCalendar = false
    }
    
    // MARK: - Networking
    // Each mutating call returns whether it succeeded and stores a message in
    // `errorMessage` on failure, so the view that triggered it can tell the user.
    
    @discardableResult
    func fetchData() async -> Bool {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let fetchedCategories = dataService.fetchCategories()
            async let fetchedExercises = dataService.fetchExercises()
            
            self.categories = try await fetchedCategories
            self.exercises = try await fetchedExercises
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
    
    @discardableResult
    func fetchLogs(userId: UUID) async -> Bool {
        do {
            self.exerciseLogs = try await dataService.fetchExerciseLogs(userId: userId)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
    
    @discardableResult
    func addLog(userId: UUID, exerciseId: UUID, weight: Double, note: String?, weightUnit: String?) async -> Bool {
        errorMessage = nil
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
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        // The insert succeeded; a failed refresh is reported but the log is saved.
        await fetchLogs(userId: userId)
        return true
    }
    
    /// Saves several logs at once (used by import). All-or-nothing; weights are in pounds.
    @discardableResult
    func addLogs(userId: UUID, items: [(exerciseId: UUID, weightInLbs: Double, note: String?)]) async -> Bool {
        errorMessage = nil
        let logs = items.map {
            ExerciseLog(id: UUID(), userId: userId, exerciseId: $0.exerciseId, weight: $0.weightInLbs,
                        timestamp: Date(), note: $0.note, weightUnit: "lbs")
        }
        do {
            try await dataService.addExerciseLogs(logs: logs)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        await fetchLogs(userId: userId)
        return true
    }
    
    @discardableResult
    func deleteLog(id: UUID, userId: UUID) async -> Bool {
        errorMessage = nil
        do {
            try await dataService.deleteExerciseLog(id: id, userId: userId)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        await fetchLogs(userId: userId)
        return true
    }
    
    @discardableResult
    func updateLog(id: UUID, userId: UUID, weight: Double, note: String?) async -> Bool {
        errorMessage = nil
        do {
            try await dataService.updateExerciseLog(id: id, userId: userId, weight: weight, note: note)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        await fetchLogs(userId: userId)
        return true
    }
    
    @discardableResult
    func addExercise(name: String, categoryId: UUID, description: String?) async -> Bool {
        errorMessage = nil
        do {
            try await dataService.addExercise(name: name, categoryId: categoryId, description: description)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        return await fetchData() // Refresh exercises
    }
    
    // MARK: - Lookups
    
    func getExerciseName(id: UUID) -> String {
        exerciseById[id]?.name ?? "Unknown Exercise"
    }
    
    func getCategoryName(id: UUID) -> String {
        categoryById[id]?.name ?? "Unknown Category"
    }
    
    /// Category name for an exercise ("" if unknown).
    func categoryName(forExerciseId exerciseId: UUID) -> String {
        guard let exercise = exerciseById[exerciseId] else { return "" }
        return categoryById[exercise.categoryId]?.name ?? ""
    }
    
    // MARK: - Colours
    // One source of truth for category colours. Keyed by category *name*, so adding or
    // reordering categories in the database never recolours existing ones.
    
    func categoryColor(forCategoryId categoryId: UUID?) -> Color {
        guard let categoryId, let category = categoryById[categoryId] else { return .primary }
        return Color.categoryColor(named: category.name)
    }
    
    func categoryColor(forExerciseId exerciseId: UUID) -> Color {
        guard let exercise = exerciseById[exerciseId] else { return .primary }
        return categoryColor(forCategoryId: exercise.categoryId)
    }
    
    /// Colours keyed by category name, for multi-series charts.
    var categoryColorsByName: [String: Color] {
        Dictionary(categories.map { ($0.name, Color.categoryColor(named: $0.name)) }, uniquingKeysWith: { first, _ in first })
    }
    
    // MARK: - Streaks
    
    /// Every day with a strength log or (when provided) a HealthKit workout.
    func workoutDays(including healthDates: Set<Date>) -> Set<Date> {
        logDays.union(healthDates)
    }
    
    /// Consecutive-day streak ending today (or yesterday, if today has no workout yet).
    func streakInfo(healthDates: Set<Date>) -> (streak: Int, hasLoggedToday: Bool) {
        let days = workoutDays(including: healthDates)
        guard !days.isEmpty else { return (0, false) }
        
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return (0, false) }
        
        let hasLoggedToday = days.contains(today)
        guard hasLoggedToday || days.contains(yesterday) else { return (0, false) }
        
        var streak = 0
        var checkDate = hasLoggedToday ? today : yesterday
        while days.contains(checkDate) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: checkDate) else { break }
            checkDate = previous
        }
        return (streak, hasLoggedToday)
    }
    
    // MARK: - Progress Calculation
    
    enum Timeframe: String, CaseIterable {
        case twoWeeks = "2W"
        case oneMonth = "1M"
        case all = "ALL"
    }
    
    /// Percentage change from `baseline` to `current`. A zero baseline (bodyweight movement
    /// that became weighted) has no meaningful percentage, so it scores `current * 10`.
    static func percentGain(from baseline: Double, to current: Double) -> Double {
        if baseline > 0 {
            return ((current - baseline) / baseline) * 100
        } else if current > 0 {
            return current * 10
        }
        return 0
    }
    
    func calculateProgress(for exerciseId: UUID) -> Progress? {
        guard let exercise = exerciseById[exerciseId] else { return nil }
        
        let logs = logsByExercise[exerciseId] ?? []   // newest first
        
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
        
        return Progress(
            exercise: exercise,
            currentWeight: currentWeight,
            previousWeight: previousWeight,
            startingWeight: startingWeight,
            personalRecord: personalRecord,
            percentGainFromPrevious: previousWeight.map { Self.percentGain(from: $0, to: currentWeight) },
            percentGainFromStart: startingWeight.map { Self.percentGain(from: $0, to: currentWeight) },
            weightUnit: "lbs"
        )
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
        let sortedDates = logsByDate.keys.sorted()
        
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
        
        let unit = weightUnit
        return sortedDates.map { date in
            ProgressChartDataPoint(
                date: date,
                weight: nil,
                percentGain: nil,
                categoryValues: logsByDate[date]?.mapValues(unit.fromLbs),   // weights shown in the chosen unit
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
            guard let exercise = exerciseById[log.exerciseId],
                  let category = categoryById[exercise.categoryId] else { continue }
            
            let date = Calendar.current.startOfDay(for: log.timestamp)
            let categoryName = category.name
            
            // Calculate percentage gain from start weight
            guard let startWeight = exerciseStartWeights[log.exerciseId] else { continue }
            let percentGain = Self.percentGain(from: startWeight, to: log.weight)
            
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
        
        let unit = weightUnit
        return sortedDates.map { date in
            ProgressChartDataPoint(
                date: date,
                weight: logsByDate[date].map(unit.fromLbs),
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
            if let maxLog = logsByExercise[exercise.id]?.max(by: { $0.weight < $1.weight }) {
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
