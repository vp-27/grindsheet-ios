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
            logRevision += 1
            dataRevision += 1
        }
    }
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
    private(set) var workoutExerciseHistory = WorkoutExerciseHistory(logsByExercise: [:])
    /// Start-of-day dates on which at least one strength log exists.
    private(set) var logDays: Set<Date> = []
    /// One summary row per exercise that has logs, most recently trained first.
    private(set) var progressItems: [ExerciseProgressItem] = []
    private(set) var progressItemById: [UUID: ExerciseProgressItem] = [:]
    /// Bumped whenever categories, exercises or logs change. Views `onChange` this to
    /// refresh cached derived state (charts, training load) without diffing arrays.
    private(set) var dataRevision = 0
    private(set) var logRevision = 0
    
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
        workoutExerciseHistory = WorkoutExerciseHistory(logsByExercise: logsByExercise)
        logDays = Set(exerciseLogs.map { calendar.startOfDay(for: $0.timestamp) })
    }
    
    private func rebuildProgressItems() {
        var items: [ExerciseProgressItem] = []
        
        for exercise in exercises {
            guard let logs = logsByExercise[exercise.id], let lastLog = logs.first,
                  let progress = calculateProgress(for: exercise.id) else { continue }
            let sessions = heaviestPerSession(logs)
            
            let isPR = progress.currentWeight == progress.personalRecord &&
                       progress.previousWeight != nil &&
                       progress.currentWeight > (progress.previousWeight ?? 0)
            
            items.append(ExerciseProgressItem(
                exercise: exercise,
                currentWeight: progress.currentWeight,
                percentGain: progress.percentGainFromPrevious,
                isPR: isPR,
                lastLogTimestamp: lastLog.timestamp,
                miniChartData: sessions.prefix(5).reversed().map { $0 }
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
    func addLog(userId: UUID, exerciseId: UUID, weight: Double, note: String?, weightUnit: String?, sets: Int? = nil, reps: Int? = nil) async -> Bool {
        errorMessage = nil
        let log = ExerciseLog(
            id: UUID(), // Placeholder, not used in insert
            userId: userId,
            exerciseId: exerciseId,
            weight: weight,
            timestamp: Date(),
            note: note,
            weightUnit: weightUnit,
            sets: sets,
            reps: reps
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
    func addLogs(userId: UUID, items: [(exerciseId: UUID, weightInLbs: Double, note: String?, sets: Int?, reps: Int?)]) async -> Bool {
        errorMessage = nil
        let logs = items.map {
            ExerciseLog(id: UUID(), userId: userId, exerciseId: $0.exerciseId, weight: $0.weightInLbs,
                        timestamp: Date(), note: $0.note, weightUnit: "lbs", sets: $0.sets, reps: $0.reps)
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
    func updateLog(id: UUID, userId: UUID, weight: Double, note: String?, sets: Int?, reps: Int?, updatesSetsReps: Bool) async -> Bool {
        errorMessage = nil
        do {
            try await dataService.updateExerciseLog(id: id, userId: userId, weight: weight, note: note, sets: sets, reps: reps, updatesSetsReps: updatesSetsReps)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        await fetchLogs(userId: userId)
        return true
    }
    
    func addExercise(name: String, categoryId: UUID, description: String?) async -> Exercise? {
        errorMessage = nil
        do {
            let exercise = try await dataService.addExercise(name: name, categoryId: categoryId, description: description)
            if !exercises.contains(where: { $0.id == exercise.id }) {
                exercises = (exercises + [exercise]).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }
            return exercise
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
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
    
    /// Readable-as-text variant (names, labels). Adapts to light/dark.
    func categoryTextColor(forCategoryId categoryId: UUID?) -> Color {
        guard let categoryId, let category = categoryById[categoryId] else { return .primary }
        return Color.categoryPalette(named: category.name).text
    }
    
    /// Fill behind white button labels.
    func categorySolidColor(forCategoryId categoryId: UUID?) -> Color {
        guard let categoryId, let category = categoryById[categoryId] else { return .brandColor }
        return Color.categoryPalette(named: category.name).solid
    }
    
    func categoryTextColor(forExerciseId exerciseId: UUID) -> Color {
        guard let exercise = exerciseById[exerciseId] else { return .primary }
        return categoryTextColor(forCategoryId: exercise.categoryId)
    }
    
    func categoryColor(forExerciseId exerciseId: UUID) -> Color {
        guard let exercise = exerciseById[exerciseId] else { return .primary }
        return categoryColor(forCategoryId: exercise.categoryId)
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

        func cutoff(relativeTo now: Date, calendar: Calendar = .current) -> Date {
            switch self {
            case .twoWeeks:
                calendar.date(byAdding: .day, value: -14, to: now) ?? now
            case .oneMonth:
                calendar.date(byAdding: .month, value: -1, to: now) ?? now
            case .all:
                .distantPast
            }
        }

        /// Keep the current range if it contains a log. Otherwise try the next wider range.
        func widened(toInclude latestLog: Date?, now: Date = .now, calendar: Calendar = .current) -> Self {
            guard let latestLog, latestLog < cutoff(relativeTo: now, calendar: calendar) else { return self }
            if self == .twoWeeks && latestLog >= Self.oneMonth.cutoff(relativeTo: now, calendar: calendar) {
                return .oneMonth
            }
            return .all
        }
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
    
    /// The heaviest weight of each training day, newest day first. A session is one day, so a
    /// warm-up logged before the working set never counts as "the last time you did it".
    private func heaviestPerSession(_ logsNewestFirst: [ExerciseLog]) -> [Double] {
        let calendar = Calendar.current
        var sessions: [Double] = []
        var currentDay: Date?
        for log in logsNewestFirst {
            let day = calendar.startOfDay(for: log.timestamp)
            if day == currentDay {
                sessions[sessions.count - 1] = max(sessions[sessions.count - 1], log.weight)
            } else {
                sessions.append(log.weight)
                currentDay = day
            }
        }
        return sessions
    }
    
    /// Your last session against the one before it, using each session's heaviest weight.
    func calculateProgress(for exerciseId: UUID) -> Progress? {
        guard let exercise = exerciseById[exerciseId] else { return nil }
        
        let logs = logsByExercise[exerciseId] ?? []   // newest first
        
        guard !logs.isEmpty else {
            return Progress(
                exercise: exercise,
                currentWeight: 0,
                previousWeight: nil,
                personalRecord: 0,
                percentGainFromPrevious: nil
            )
        }
        
        let sessions = heaviestPerSession(logs)
        let currentWeight = sessions[0]
        let previousWeight = sessions.count > 1 ? sessions[1] : nil
        let personalRecord = sessions.max() ?? 0
        
        return Progress(
            exercise: exercise,
            currentWeight: currentWeight,
            previousWeight: previousWeight,
            personalRecord: personalRecord,
            percentGainFromPrevious: previousWeight.map { Self.percentGain(from: $0, to: currentWeight) }
        )
    }
    
    /// The heaviest logged weight on each day with an observation, in ascending date order.
    func getExerciseProgressChartData(exerciseId: UUID, timeframe: Timeframe) -> [ProgressChartDataPoint] {
        guard let logs = logsByExercise[exerciseId] else { return [] }
        let cutoff = timeframe.cutoff(relativeTo: .now)
        let calendar = Calendar.current
        var heaviestByDay: [Date: Double] = [:]

        for log in logs {
            if timeframe != .all && log.timestamp < cutoff { break }
            let day = calendar.startOfDay(for: log.timestamp)
            heaviestByDay[day] = max(heaviestByDay[day] ?? log.weight, log.weight)
        }

        return heaviestByDay.map { date, weight in
            ProgressChartDataPoint(date: date, weight: weightUnit.fromLbs(weight))
        }
        .sorted { $0.date < $1.date }
    }

    /// The trend for the chosen range, widened to the next range(s) when there are too few points to
    /// draw a trend. Never narrows, so a range with enough data is left alone. Pass `adapt: false`
    /// once the user has picked a range themselves.
    func adaptiveStrengthTrend(categoryId: UUID?, timeframe: Timeframe, adapt: Bool) -> (timeframe: Timeframe, trend: StrengthTrend) {
        var chosen = timeframe
        var trend = strengthTrend(categoryId: categoryId, timeframe: chosen)
        guard adapt, trend.points.count < Self.minimumTrendPoints else { return (chosen, trend) }
        
        let order = Timeframe.allCases
        if let index = order.firstIndex(of: timeframe) {
            for wider in order[(index + 1)...] {
                let candidate = strengthTrend(categoryId: categoryId, timeframe: wider)
                if candidate.points.count >= Self.minimumTrendPoints {
                    chosen = wider
                    trend = candidate
                    break
                }
            }
        }
        return (chosen, trend)
    }
    
    /// Points needed before a line says anything about direction.
    static let minimumTrendPoints = 3
    
    /// Strength progress across all lifts, or one category's lifts, over the timeframe.
    func strengthTrend(categoryId: UUID?, timeframe: Timeframe) -> StrengthTrend {
        let calendar = Calendar.current
        let lifts: [StrengthTrend.LiftHistory] = exercises
            .filter { categoryId == nil || $0.categoryId == categoryId }
            .compactMap { exercise in
                guard let logs = logsByExercise[exercise.id], !logs.isEmpty else { return nil }
                var heaviestByDay: [Date: Double] = [:]
                for log in logs {
                    let day = calendar.startOfDay(for: log.timestamp)
                    heaviestByDay[day] = max(heaviestByDay[day] ?? 0, log.weight)
                }
                return StrengthTrend.LiftHistory(id: exercise.id, name: exercise.name, sessions: heaviestByDay.map { (day: $0.key, weight: $0.value) })
            }
        let windowStart: Date? = timeframe == .all ? nil : timeframe.cutoff(relativeTo: .now)
        return StrengthTrend.compute(lifts: lifts, windowStart: windowStart)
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
}
