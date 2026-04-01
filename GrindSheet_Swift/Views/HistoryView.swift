import SwiftUI
import Supabase

// MARK: - Workout Type Filter for integrated history
enum WorkoutTypeFilter: String, CaseIterable {
    case all = "All"
    case strength = "Strength"
    case cardio = "Cardio"
    
    var icon: String {
        switch self {
        case .all: return "figure.mixed.cardio"
        case .strength: return "dumbbell.fill"
        case .cardio: return "heart.fill"
        }
    }
}

// MARK: - Unified History Item (combines ExerciseLog and WorkoutSummary)
enum UnifiedHistoryItem: Identifiable {
    case exerciseLog(ExerciseLog)
    case healthWorkout(WorkoutSummary)
    
    var id: String {
        switch self {
        case .exerciseLog(let log): return "log-\(log.id)"
        case .healthWorkout(let workout): return "workout-\(workout.id)"
        }
    }
    
    var timestamp: Date {
        switch self {
        case .exerciseLog(let log): return log.timestamp
        case .healthWorkout(let workout): return workout.startDate
        }
    }
    
    var isStrength: Bool {
        switch self {
        case .exerciseLog: return true
        case .healthWorkout: return false
        }
    }
}

struct HistoryView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel
    
    @State private var searchQuery: String = ""
    @State private var selectedCategory: UUID? = nil
    @State private var sortOrder: SortOrder = .newest
    @State private var workoutTypeFilter: WorkoutTypeFilter = .all
    @State private var isStreakCalendarExpanded: Bool = true
    @State private var selectedDate: Date? = nil  // For filtering by specific date from calendar
    @State private var showProfileSheet = false
    
    // Edit sheet state
    @State private var editingLog: ExerciseLog? = nil
    @State private var editWeight: String = ""
    @State private var editNote: String = ""
    
    // Delete confirmation state
    @State private var logToDelete: ExerciseLog? = nil
    @State private var showDeleteConfirmation = false
    
    enum SortOrder: String, CaseIterable {
        case newest = "Newest"
        case oldest = "Oldest"
    }
    
    // Streak calculation - combines GrindSheet logs AND HealthKit workouts
    var streakInfo: (streak: Int, hasLoggedToday: Bool) {
        let calendar = Calendar.current
        
        let grindSheetDates = Set(appViewModel.exerciseLogs.map { calendar.startOfDay(for: $0.timestamp) })
        let healthKitDates = healthViewModel.workoutDatesForStreak
        let allDates = grindSheetDates.union(healthKitDates).sorted(by: >)
        
        guard !allDates.isEmpty else { return (0, false) }
        
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        
        let hasLoggedToday = allDates.contains(today)
        
        guard allDates.contains(today) || allDates.contains(yesterday) else { return (0, false) }
        
        var streak = 0
        var checkDate = hasLoggedToday ? today : yesterday
        
        while allDates.contains(checkDate) {
            streak += 1
            checkDate = calendar.date(byAdding: .day, value: -1, to: checkDate)!
        }
        
        return (streak, hasLoggedToday)
    }
    
    // All workout dates for calendar
    var allWorkoutDates: Set<Date> {
        let grindSheetDates = Set(appViewModel.exerciseLogs.map { Calendar.current.startOfDay(for: $0.timestamp) })
        return grindSheetDates.union(healthViewModel.workoutDatesForStreak)
    }
    
    // Filtered and grouped logs (legacy - for strength-only view)
    var groupedLogs: [(date: Date, logs: [ExerciseLog])] {
        var filtered = appViewModel.exerciseLogs
        
        // Search filter
        if !searchQuery.isEmpty {
            let query = searchQuery.lowercased()
            filtered = filtered.filter { log in
                let exerciseName = appViewModel.getExerciseName(id: log.exerciseId).lowercased()
                let categoryName = getCategoryName(for: log.exerciseId).lowercased()
                let note = log.note?.lowercased() ?? ""
                return exerciseName.contains(query) || categoryName.contains(query) || note.contains(query)
            }
        }
        
        // Category filter
        if let categoryId = selectedCategory {
            let categoryExercises = appViewModel.exercises.filter { $0.categoryId == categoryId }.map { $0.id }
            filtered = filtered.filter { categoryExercises.contains($0.exerciseId) }
        }
        
        // Sort
        filtered.sort { log1, log2 in
            sortOrder == .newest ? log1.timestamp > log2.timestamp : log1.timestamp < log2.timestamp
        }
        
        // Group by date
        let grouped = Dictionary(grouping: filtered) { log in
            Calendar.current.startOfDay(for: log.timestamp)
        }
        
        let sortedDates = grouped.keys.sorted { sortOrder == .newest ? $0 > $1 : $0 < $1 }
        
        return sortedDates.map { date in
            (date, grouped[date]!)
        }
    }
    
    // Unified history (combines ExerciseLogs + HealthKit Workouts)
    var unifiedGroupedHistory: [(date: Date, items: [UnifiedHistoryItem])] {
        let calendar = Calendar.current
        var allItems: [UnifiedHistoryItem] = []
        
        // Add exercise logs (if showing strength or all)
        if workoutTypeFilter != .cardio {
            var filteredLogs = appViewModel.exerciseLogs
            
            // Date filter (from calendar selection)
            if let filterDate = selectedDate {
                filteredLogs = filteredLogs.filter { 
                    calendar.isDate($0.timestamp, inSameDayAs: filterDate)
                }
            }
            
            // Search filter
            if !searchQuery.isEmpty {
                let query = searchQuery.lowercased()
                filteredLogs = filteredLogs.filter { log in
                    let exerciseName = appViewModel.getExerciseName(id: log.exerciseId).lowercased()
                    let categoryName = getCategoryName(for: log.exerciseId).lowercased()
                    let note = log.note?.lowercased() ?? ""
                    return exerciseName.contains(query) || categoryName.contains(query) || note.contains(query)
                }
            }
            
            // Category filter (only applies to strength)
            if let categoryId = selectedCategory {
                let categoryExercises = appViewModel.exercises.filter { $0.categoryId == categoryId }.map { $0.id }
                filteredLogs = filteredLogs.filter { categoryExercises.contains($0.exerciseId) }
            }
            
            allItems.append(contentsOf: filteredLogs.map { .exerciseLog($0) })
        }
        
        // Add HealthKit workouts (if showing cardio or all)
        if workoutTypeFilter != .strength && healthViewModel.isHealthEnabled && healthViewModel.isAuthorized {
            var healthWorkouts = healthViewModel.recentWorkouts
            
            // Date filter (from calendar selection)
            if let filterDate = selectedDate {
                healthWorkouts = healthWorkouts.filter { 
                    calendar.isDate($0.startDate, inSameDayAs: filterDate)
                }
            }
            
            // Search filter for workouts
            if !searchQuery.isEmpty {
                let query = searchQuery.lowercased()
                healthWorkouts = healthWorkouts.filter { workout in
                    workout.type.lowercased().contains(query)
                }
            }
            
            allItems.append(contentsOf: healthWorkouts.map { .healthWorkout($0) })
        }
        
        // Sort
        allItems.sort { item1, item2 in
            sortOrder == .newest ? item1.timestamp > item2.timestamp : item1.timestamp < item2.timestamp
        }
        
        // Group by date
        let grouped = Dictionary(grouping: allItems) { item in
            calendar.startOfDay(for: item.timestamp)
        }
        
        let sortedDates = grouped.keys.sorted { sortOrder == .newest ? $0 > $1 : $0 < $1 }
        
        return sortedDates.map { date in
            (date, grouped[date]!)
        }
    }
    
    func getCategoryName(for exerciseId: UUID) -> String {
        guard let exercise = appViewModel.exercises.first(where: { $0.id == exerciseId }),
              let category = appViewModel.categories.first(where: { $0.id == exercise.categoryId }) else {
            return ""
        }
        return category.name
    }
    
    func getCategoryColor(for exerciseId: UUID) -> Color {
        guard let exercise = appViewModel.exercises.first(where: { $0.id == exerciseId }),
              let categoryIndex = appViewModel.categories.firstIndex(where: { $0.id == exercise.categoryId }) else {
            return .primary
        }
        return Color.categoryColor(for: categoryIndex)
    }
    
    func getExercise(for exerciseId: UUID) -> Exercise? {
        appViewModel.exercises.first(where: { $0.id == exerciseId })
    }
    
    var body: some View {
        NavigationStack {
            Group {
                if appViewModel.exerciseLogs.isEmpty && healthViewModel.recentWorkouts.isEmpty {
                    emptyStateView
                } else if unifiedGroupedHistory.isEmpty && selectedDate == nil && searchQuery.isEmpty {
                    // Only show full noResultsView if there's genuinely no data (not just filtered out)
                    noResultsView
                } else {
                    // Always show list view when we have data or active filters
                    unifiedHistoryListView
                }
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showProfileSheet = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 20, weight: .semibold))
                    }
                    .accessibilityLabel("Open profile")
                }
            }
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
                await healthViewModel.fetchAllHealthData()
            }
            .sheet(item: $editingLog) { log in
                EditLogSheet(
                    log: log,
                    exerciseName: appViewModel.getExerciseName(id: log.exerciseId),
                    categoryColor: getCategoryColor(for: log.exerciseId),
                    onSave: { weight, note in
                        Task {
                            if let userId = authViewModel.user?.id {
                                await appViewModel.updateLog(id: log.id, userId: userId, weight: weight, note: note)
                            }
                        }
                    }
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showProfileSheet) {
                ProfileView()
                    .environmentObject(authViewModel)
                    .environmentObject(appViewModel)
                    .environmentObject(healthViewModel)
            }
            .alert("Delete Log", isPresented: $showDeleteConfirmation) {
                Button("Cancel", role: .cancel) {
                    logToDelete = nil
                }
                Button("Delete", role: .destructive) {
                    if let log = logToDelete {
                        Task {
                            if let userId = authViewModel.user?.id {
                                await appViewModel.deleteLog(id: log.id, userId: userId)
                            }
                        }
                    }
                    logToDelete = nil
                }
            } message: {
                Text("Are you sure you want to delete this log? This action cannot be undone.")
            }
        }
    }
    
    // MARK: - Empty State
    private var emptyStateView: some View {
        VStack {
            Spacer()
            EmptyStateView(
                icon: "clock.fill",
                title: "No Exercise History",
                message: "Start logging exercises to see your history here!"
            )
            .padding(.horizontal, 20)
            Spacer()
        }
    }
    
    // MARK: - No Results
    private var noResultsView: some View {
        VStack {
            Spacer()
            EmptyStateView(
                icon: selectedDate != nil ? "calendar.badge.exclamationmark" : "magnifyingglass",
                title: selectedDate != nil ? "No Workouts Found" : "No Results Found",
                message: selectedDate != nil 
                    ? "No workouts recorded for \(selectedDate!.formattedRelative())"
                    : "Try adjusting your filters",
                action: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        searchQuery = ""
                        selectedCategory = nil
                        selectedDate = nil
                        workoutTypeFilter = .all
                    }
                },
                actionTitle: "Clear All Filters"
            )
            .padding(.horizontal, 20)
            Spacer()
        }
    }
    
    // MARK: - Category Filter Bar
    private var categoryFilterBar: some View {
        let categoryItems: [ScrollableSegmentPicker<UUID>.SegmentItem] = appViewModel.categories.enumerated().map { index, category in
            ScrollableSegmentPicker<UUID>.SegmentItem(
                id: category.id,
                title: category.name,
                color: Color.categoryColor(for: index)
            )
        }
        
        return ScrollableSegmentPicker<UUID>(
            items: categoryItems,
            selection: $selectedCategory,
            showAllOption: true,
            allOptionTitle: "All"
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
    
    // MARK: - History List (Legacy - Native iOS List with Swipe Actions)
    private var historyListView: some View {
        List {
            Section {
                categoryFilterBar
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            
            ForEach(groupedLogs, id: \.date) { group in
                Section {
                    ForEach(group.logs) { log in
                        let color = getCategoryColor(for: log.exerciseId)
                        let exerciseName = appViewModel.getExerciseName(id: log.exerciseId)
                        let exercise = getExercise(for: log.exerciseId)
                        
                        HistoryLogRow(
                            log: log,
                            exerciseName: exerciseName,
                            categoryColor: color,
                            exercise: exercise
                        )
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                logToDelete = log
                                showDeleteConfirmation = true
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                editingLog = log
                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(color)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingLog = log
                        }
                    }
                } header: {
                    HStack {
                        Text(group.date.formattedRelative())
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                            .textCase(nil)
                        
                        Spacer()
                        
                        Text("\(group.logs.count) workout\(group.logs.count != 1 ? "s" : "")")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listStyle(.insetGrouped)
    }
    
    // MARK: - Unified History List (with Streak Calendar)
    private var unifiedHistoryListView: some View {
        List {
            // Streak Calendar Section (collapsible)
            Section {
                streakCalendarHeader
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            
            // Filter Section (combined workout type + optional category)
            Section {
                VStack(spacing: 12) {
                    // Date filter indicator (when filtering by date)
                    if let filterDate = selectedDate {
                        HStack {
                            Image(systemName: "calendar")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.accentColor)
                            
                            Text("Showing: \(filterDate.formattedRelative())")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.primary)
                            
                            Spacer()
                            
                            Button {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    selectedDate = nil
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.accentColor.opacity(0.12))
                        )
                    }
                    
                    // Workout Type Filter (All / Strength / Cardio)
                    workoutTypeFilterBar
                    
                    // Category filter (only when Strength or All is selected)
                    if workoutTypeFilter == .strength {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Filter by Category")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                                .padding(.leading, 16)
                            
                            categoryFilterBar
                        }
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.95, anchor: .top).combined(with: .opacity),
                            removal: .scale(scale: 0.95, anchor: .top).combined(with: .opacity)
                        ))
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: workoutTypeFilter)
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selectedDate)
                .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 12, trailing: 0))
                .listRowBackground(Color.clear)
            }
            
            // Unified history grouped by date
            ForEach(unifiedGroupedHistory, id: \.date) { group in
                Section {
                    ForEach(group.items) { item in
                        switch item {
                        case .exerciseLog(let log):
                            let color = getCategoryColor(for: log.exerciseId)
                            let exerciseName = appViewModel.getExerciseName(id: log.exerciseId)
                            let exercise = getExercise(for: log.exerciseId)
                            
                            HistoryLogRow(
                                log: log,
                                exerciseName: exerciseName,
                                categoryColor: color,
                                exercise: exercise
                            )
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    logToDelete = log
                                    showDeleteConfirmation = true
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    editingLog = log
                                } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                                .tint(color)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                editingLog = log
                            }
                            
                        case .healthWorkout(let workout):
                            HealthWorkoutRow(workout: workout)
                        }
                    }
                } header: {
                    HStack {
                        Text(group.date.formattedRelative())
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                            .textCase(nil)
                        
                        Spacer()
                        
                        Text("\(group.items.count) workout\(group.items.count != 1 ? "s" : "")")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            
            // Inline empty state when filters result in no data
            if unifiedGroupedHistory.isEmpty {
                Section {
                    VStack(spacing: 16) {
                        Image(systemName: selectedDate != nil ? "calendar.badge.exclamationmark" : "magnifyingglass")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary.opacity(0.5))
                        
                        VStack(spacing: 4) {
                            Text(selectedDate != nil ? "No Workouts Found" : "No Results")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.primary)
                            
                            Text(selectedDate != nil 
                                ? "No workouts recorded for \(selectedDate!.formattedRelative())"
                                : "Try adjusting your filters")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                searchQuery = ""
                                selectedCategory = nil
                                selectedDate = nil
                                workoutTypeFilter = .all
                            }
                        } label: {
                            Text("Clear All Filters")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.accentColor)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 10)
                                .background(
                                    Capsule()
                                        .fill(Color.accentColor.opacity(0.15))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.insetGrouped)
    }
    
    // MARK: - Streak Calendar Header
    private var streakCalendarHeader: some View {
        VStack(spacing: 12) {
            // Streak summary + collapse toggle
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    isStreakCalendarExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    // Flame icon
                    ZStack {
                        if streakInfo.streak > 0 && streakInfo.hasLoggedToday {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(
                                    LinearGradient(colors: [.orange, .red], startPoint: .bottom, endPoint: .top)
                                )
                                .blur(radius: 8)
                                .opacity(0.5)
                        }
                        
                        Image(systemName: "flame.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(
                                streakInfo.streak > 0 && streakInfo.hasLoggedToday ?
                                LinearGradient(colors: [.orange, .red], startPoint: .bottom, endPoint: .top) :
                                LinearGradient(colors: [.gray.opacity(0.5), .gray], startPoint: .bottom, endPoint: .top)
                            )
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(streakInfo.streak)")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(streakInfo.streak > 0 && streakInfo.hasLoggedToday ? .primary : .secondary)
                            
                            Text("Day Streak")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        if streakInfo.hasLoggedToday {
                            Text("You've logged today!")
                                .font(.system(size: 12))
                                .foregroundColor(.green)
                        } else if streakInfo.streak > 0 {
                            Text("Log today to keep your streak!")
                                .font(.system(size: 12))
                                .foregroundColor(.orange)
                        }
                    }
                    
                    Spacer()
                    
                    Image(systemName: isStreakCalendarExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.regularMaterial)
                )
            }
            .buttonStyle(.plain)
            
            // Collapsible calendar
            if isStreakCalendarExpanded {
                StreakMiniCalendar(
                    workoutDates: allWorkoutDates, 
                    selectedDate: $selectedDate
                )
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.95, anchor: .top).combined(with: .opacity),
                    removal: .scale(scale: 0.95, anchor: .top).combined(with: .opacity)
                ))
            }
        }
        .padding(.vertical, 8)
    }
    
    // MARK: - Workout Type Filter Bar
    private var workoutTypeFilterBar: some View {
        HStack(spacing: 8) {
            ForEach(WorkoutTypeFilter.allCases, id: \.self) { filter in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        workoutTypeFilter = filter
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: filter.icon)
                            .font(.system(size: 12, weight: .semibold))
                        Text(filter.rawValue)
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(workoutTypeFilter == filter ? filterColor(for: filter) : Color(UIColor.tertiarySystemFill))
                    )
                    .foregroundColor(workoutTypeFilter == filter ? .white : .primary)
                }
                .buttonStyle(.plain)
            }
            
            Spacer()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 16)
    }
    
    private func filterColor(for filter: WorkoutTypeFilter) -> Color {
        switch filter {
        case .all: return .accentColor
        case .strength: return Color(hex: "FF9500")  // Orange for strength
        case .cardio: return Color(hex: "32D74B")    // Apple Workout green
        }
    }
}

// MARK: - History Log Row (Simplified for native List)
struct HistoryLogRow: View {
    let log: ExerciseLog
    let exerciseName: String
    let categoryColor: Color
    let exercise: Exercise?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Exercise name row
            HStack {
                Text(exerciseName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(categoryColor)
                
                Spacer()
                
                // Time
                Text(log.timestamp.formattedTime())
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            
            // Weight row
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(log.weight.formatted())
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text("lbs")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
            }
            
            // Note (full display, not truncated)
            if let note = log.note, !note.isEmpty {
                Text(note)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(UIColor.tertiarySystemFill))
                    )
            }
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Edit Log Sheet
struct EditLogSheet: View {
    let log: ExerciseLog
    let exerciseName: String
    let categoryColor: Color
    let onSave: (Double, String?) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var weight: String
    @State private var note: String
    @FocusState private var focusedField: Field?
    
    enum Field {
        case weight, note
    }
    
    init(log: ExerciseLog, exerciseName: String, categoryColor: Color, onSave: @escaping (Double, String?) -> Void) {
        self.log = log
        self.exerciseName = exerciseName
        self.categoryColor = categoryColor
        self.onSave = onSave
        _weight = State(initialValue: "\(Int(log.weight))")
        _note = State(initialValue: log.note ?? "")
    }
    
    var body: some View {
        NavigationStack {
            Form {
                // Exercise header with category color accent
                Section {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exerciseName)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(categoryColor)
                            
                            Text(log.timestamp, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        Text(log.timestamp, format: .dateTime.hour().minute())
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .listRowBackground(
                        categoryColor.opacity(0.1)
                    )
                }
                
                Section {
                    HStack {
                        Text("Weight")
                            .foregroundColor(.secondary)
                        Spacer()
                        HStack(spacing: 4) {
                            TextField("0", text: $weight)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .focused($focusedField, equals: .weight)
                                .frame(width: 80)
                            Text("lbs")
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("Weight")
                } footer: {
                    Text("Enter your weight for this exercise")
                }
                
                Section("Note") {
                    TextField("How did it feel?", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                        .focused($focusedField, equals: .note)
                }
            }
            .scrollContentBackground(.hidden)
            .themeBackground(categoryColor)
            .navigationTitle("Edit Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Back")
                        }
                        .foregroundColor(categoryColor)
                    }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let weightValue = Double(weight) {
                            let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                            impactFeedback.impactOccurred()
                            onSave(weightValue, note.isEmpty ? nil : note)
                            dismiss()
                        }
                    }
                    .disabled(Double(weight) == nil)
                }
            }
        }
    }
}

// MARK: - Streak Mini Calendar (for History view header)
struct StreakMiniCalendar: View {
    let workoutDates: Set<Date>
    @Binding var selectedDate: Date?
    
    @State private var displayedMonth: Date = Date()
    @State private var dragOffset: CGFloat = 0
    private let calendar = Calendar.current
    
    var body: some View {
        VStack(spacing: 12) {
            // Month navigation with improved tap targets
            HStack(spacing: 0) {
                Button {
                    navigateMonth(by: -1)
                } label: {
                    Image(systemName: "chevron.left.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(.primary, Color(UIColor.tertiarySystemFill))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                // Month/Year - tappable to go to today
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        displayedMonth = Date()
                        selectedDate = nil
                    }
                } label: {
                    VStack(spacing: 2) {
                        Text(displayedMonth, format: .dateTime.month(.wide))
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.primary)
                        Text(displayedMonth, format: .dateTime.year())
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                Button {
                    navigateMonth(by: 1)
                } label: {
                    Image(systemName: "chevron.right.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(
                            isCurrentMonth ? Color.secondary.opacity(0.3) : .primary,
                            Color(UIColor.tertiarySystemFill)
                        )
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .disabled(isCurrentMonth)
            }
            
            // Day headers
            let daySymbols = calendar.veryShortWeekdaySymbols
            HStack(spacing: 0) {
                ForEach(daySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            
            // Calendar grid with swipe gesture
            let days = generateMonthDays()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, date in
                    if let date = date {
                        MiniCalendarDayCell(
                            date: date,
                            isWorkoutDay: workoutDates.contains(calendar.startOfDay(for: date)),
                            isToday: calendar.isDateInToday(date),
                            isCurrentMonth: calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month),
                            isSelected: selectedDate.map { calendar.isDate($0, inSameDayAs: date) } ?? false,
                            onTap: {
                                if workoutDates.contains(calendar.startOfDay(for: date)) {
                                    handleDateTap(date)
                                }
                            }
                        )
                    } else {
                        Color.clear
                            .frame(height: 32)
                    }
                }
            }
            .offset(x: dragOffset)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        dragOffset = value.translation.width * 0.3
                    }
                    .onEnded { value in
                        let threshold: CGFloat = 50
                        if value.translation.width > threshold {
                            navigateMonth(by: -1)
                        } else if value.translation.width < -threshold && !isCurrentMonth {
                            navigateMonth(by: 1)
                        }
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            dragOffset = 0
                        }
                    }
            )
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
    }
    
    private var isCurrentMonth: Bool {
        calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month)
    }
    
    private func navigateMonth(by value: Int) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            displayedMonth = calendar.date(byAdding: .month, value: value, to: displayedMonth) ?? displayedMonth
        }
        // Haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
    }
    
    private func handleDateTap(_ date: Date) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            if selectedDate.map({ calendar.isDate($0, inSameDayAs: date) }) ?? false {
                // Tapping same date clears selection
                selectedDate = nil
            } else {
                selectedDate = calendar.startOfDay(for: date)
            }
        }
        // Haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
    }
    
    private func generateMonthDays() -> [Date?] {
        guard let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: displayedMonth)),
              let monthRange = calendar.range(of: .day, in: .month, for: displayedMonth) else {
            return []
        }
        
        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let leadingEmptyDays = (firstWeekday - calendar.firstWeekday + 7) % 7
        
        var days: [Date?] = Array(repeating: nil, count: leadingEmptyDays)
        
        for day in monthRange {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) {
                days.append(date)
            }
        }
        
        while days.count % 7 != 0 {
            days.append(nil)
        }
        
        return days
    }
}

// MARK: - Mini Calendar Day Cell
struct MiniCalendarDayCell: View {
    let date: Date
    let isWorkoutDay: Bool
    let isToday: Bool
    let isCurrentMonth: Bool
    let isSelected: Bool
    let onTap: () -> Void
    
    private let calendar = Calendar.current
    
    var body: some View {
        Button(action: onTap) {
            ZStack {
                // Selection ring (outside workout indicator)
                if isSelected {
                    Circle()
                        .strokeBorder(Color.accentColor, lineWidth: 2.5)
                        .frame(width: 30, height: 30)
                }
                
                // Workout day indicator
                if isWorkoutDay {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.orange.opacity(0.9), Color.red.opacity(0.9)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 26, height: 26)
                }
                
                // Today indicator (only if not a workout day)
                if isToday && !isWorkoutDay {
                    Circle()
                        .strokeBorder(Color.accentColor, lineWidth: 1.5)
                        .frame(width: 26, height: 26)
                }
                
                Text("\(calendar.component(.day, from: date))")
                    .font(.system(size: 13, weight: isToday || isSelected ? .bold : .medium))
                    .foregroundColor(
                        isWorkoutDay ? .white :
                        isToday ? .accentColor :
                        isCurrentMonth ? .primary : .secondary.opacity(0.4)
                    )
            }
            .frame(width: 36, height: 32)  // Larger tap target
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isWorkoutDay)  // Only workout days are tappable
        .opacity(isWorkoutDay || isToday ? 1 : (isCurrentMonth ? 0.8 : 0.4))
    }
}

// MARK: - Health Workout Row (for HealthKit workouts in history)
struct HealthWorkoutRow: View {
    let workout: WorkoutSummary
    
    // Apple Fitness/Workout app green
    private let appleWorkoutGreen = Color(hex: "32D74B")
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Workout type + time
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: workout.icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(appleWorkoutGreen)
                    
                    Text(workout.type)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(appleWorkoutGreen)
                }
                
                // Apple Watch badge
                HStack(spacing: 3) {
                    Image(systemName: "applewatch")
                        .font(.system(size: 10))
                    Text("Watch")
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundColor(appleWorkoutGreen.opacity(0.8))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(appleWorkoutGreen.opacity(0.15))
                )
                
                Spacer()
                
                Text(workout.startDate.formattedTime())
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            
            // Duration + Calories + Distance (if applicable)
            HStack(spacing: 16) {
                // Duration
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Text(formatDuration(workout.duration))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.primary)
                }
                
                // Calories
                if workout.calories > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "flame")
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                        Text("\(Int(workout.calories)) cal")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.primary)
                    }
                }
                
                // Distance (if applicable)
                if workout.distanceValue > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 12))
                            .foregroundColor(.green)
                        Text(formatDistance(workout.distanceValue))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.primary)
                    }
                }
                
                Spacer()
            }
        }
        .padding(.vertical, 8)
    }
    
    private func formatDuration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        if minutes >= 60 {
            let hours = minutes / 60
            let remainingMinutes = minutes % 60
            return "\(hours)h \(remainingMinutes)m"
        }
        return "\(minutes) min"
    }
    
    private func formatDistance(_ meters: Double) -> String {
        let km = meters / 1000
        if km >= 1 {
            return String(format: "%.1f km", km)
        }
        return "\(Int(meters)) m"
    }
}

