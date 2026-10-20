import SwiftUI
import Supabase

// MARK: - Exercise Type Filter for integrated history
enum WorkoutTypeFilter: String, CaseIterable {
    case all = "All"
    case strength = "Strength"
    case cardio = "Cardio"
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
}

struct HistoryView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel
    
    @State private var searchQuery: String = ""
    @State private var isSearching = false
    @State private var workoutTypeFilter: WorkoutTypeFilter = .all
    @State private var isStreakCalendarExpanded: Bool = false
    @State private var selectedDate: Date? = nil  // For filtering by specific date from calendar
    
    // Edit / delete state (sheet + alerts are attached by `.logActions`)
    @State private var editingLog: ExerciseLog? = nil
    @State private var logToDelete: ExerciseLog? = nil
    
    // Streak across strength logs AND HealthKit workouts
    private var streakInfo: (streak: Int, hasLoggedToday: Bool) {
        appViewModel.streakInfo(healthDates: healthViewModel.workoutDatesForStreak)
    }
    
    // All workout dates for the calendar
    private var allWorkoutDates: Set<Date> {
        appViewModel.workoutDays(including: healthViewModel.workoutDatesForStreak)
    }
    
    private var normalizedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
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
            
            // Search: exercise name, category or note
            if !normalizedQuery.isEmpty {
                filteredLogs = filteredLogs.filter { log in
                    appViewModel.getExerciseName(id: log.exerciseId).lowercased().contains(normalizedQuery)
                        || appViewModel.categoryName(forExerciseId: log.exerciseId).lowercased().contains(normalizedQuery)
                        || (log.note?.lowercased().contains(normalizedQuery) ?? false)
                }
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
            
            if !normalizedQuery.isEmpty {
                healthWorkouts = healthWorkouts.filter { $0.type.lowercased().contains(normalizedQuery) }
            }
            
            allItems.append(contentsOf: healthWorkouts.map { .healthWorkout($0) })
        }
        
        // Newest first
        allItems.sort { $0.timestamp > $1.timestamp }
        
        // Group by date
        let grouped = Dictionary(grouping: allItems) { item in
            calendar.startOfDay(for: item.timestamp)
        }
        
        let sortedDates = grouped.keys.sorted(by: >)
        
        return sortedDates.map { date in
            (date, grouped[date]!)
        }
    }
    
    private func getCategoryColor(for exerciseId: UUID) -> Color {
        appViewModel.categoryColor(forExerciseId: exerciseId)
    }

    private var historyHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            Text("History")
                .font(.brandTitle(size: 34))
                .foregroundColor(.brandColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer(minLength: 8)

            Button {
                Haptics.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                    isSearching.toggle()
                    if !isSearching { searchQuery = "" }
                }
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isSearching ? .brandColor : .primary)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel(isSearching ? "Close search" : "Search history")

            Button {
                Haptics.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                    isStreakCalendarExpanded.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(
                            streakInfo.streak > 0 && streakInfo.hasLoggedToday ?
                            LinearGradient(colors: [.orange, .red], startPoint: .bottom, endPoint: .top) :
                            LinearGradient(colors: [.secondary], startPoint: .bottom, endPoint: .top)
                        )
                    Image(systemName: "calendar")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                }
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .accessibilityLabel(isStreakCalendarExpanded ? "Hide streak calendar" : "Show streak calendar")
            .accessibilityHint("Toggles the streak calendar in history")
        }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                historyHeader
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                if isSearching {
                    InlineSearchField(text: $searchQuery, prompt: "Search exercises, categories, notes") {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                            isSearching = false
                            searchQuery = ""
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                Group {
                    if appViewModel.exerciseLogs.isEmpty && healthViewModel.recentWorkouts.isEmpty {
                        emptyStateView
                    } else {
                        // Always show the list when there is data, so the filter bar and
                        // calendar stay reachable even if the current filter matches nothing
                        unifiedHistoryListView
                    }
                }
            }
            .themeBackground(.brandColor)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                applyPendingCalendarExpansionIfNeeded()
            }
            .onChange(of: appViewModel.shouldExpandHistoryCalendar) { _, _ in
                applyPendingCalendarExpansionIfNeeded()
            }
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
                await healthViewModel.fetchAllHealthData()
            }
            .logActions(editing: $editingLog, deleting: $logToDelete)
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
    
    // MARK: - Unified History List (with Streak Calendar)
    private var unifiedHistoryListView: some View {
        // Computed once per render (filtering + grouping is not free)
        let groups = unifiedGroupedHistory
        return List {
            // Streak calendar is fully controlled by the nav-bar toggle for a denser top section.
            if isStreakCalendarExpanded {
                Section {
                    StreakMiniCalendar(
                        workoutDates: allWorkoutDates,
                        selectedDate: $selectedDate
                    )
                    .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                }
            }
            
            // Filter Section
            Section {
                VStack(spacing: 12) {
                    // Date filter indicator (when filtering by date)
                    if let filterDate = selectedDate {
                        HStack {
                            Image(systemName: "calendar")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.brandColor)
                            
                            Text("Showing: \(filterDate.formattedRelative())")
                                .scaledFont(size: 14, weight: .medium)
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
                        .padding(.vertical, 4)
                    }
                    
                    // Exercise Type Filter (All / Strength / Cardio)
                    workoutTypeFilterBar
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: workoutTypeFilter)
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selectedDate)
                .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }
            
            // Unified history grouped by date
            ForEach(groups, id: \.date) { group in
                Section {
                    ForEach(group.items) { item in
                        switch item {
                        case .exerciseLog(let log):
                            let color = getCategoryColor(for: log.exerciseId)
                            let exerciseName = appViewModel.getExerciseName(id: log.exerciseId)
                            
                            LogEntryRow(log: log, title: exerciseName, accent: color)
                            .padding(.vertical, 8)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    logToDelete = log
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
                            .scaledFont(size: 16, weight: .semibold)
                            .foregroundColor(.primary)
                            .textCase(nil)
                        
                        Spacer()
                        
                        Text("\(group.items.count) exercise\(group.items.count != 1 ? "s" : "")")
                            .scaledFont(size: 12)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            
            // Inline empty state when filters result in no data
            if groups.isEmpty {
                Section {
                    VStack(spacing: 16) {
                        Image(systemName: selectedDate != nil ? "calendar.badge.exclamationmark" : "magnifyingglass")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary.opacity(0.5))
                        
                        VStack(spacing: 4) {
                            Text(selectedDate != nil ? "No Exercises Found" : "No Results")
                                .scaledFont(size: 17, weight: .semibold)
                                .foregroundColor(.primary)
                            
                            Text(selectedDate != nil 
                                ? "No exercises recorded for \(selectedDate!.formattedRelative())"
                                : "Try adjusting your filters")
                                .scaledFont(size: 14)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                selectedDate = nil
                                searchQuery = ""
                                workoutTypeFilter = .all
                            }
                        } label: {
                            Text("Clear All Filters")
                                .scaledFont(size: 15, weight: .semibold)
                                .foregroundColor(.brandColor)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 10)
                                .background(
                                    Capsule()
                                        .fill(Color.brandColor.opacity(0.15))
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
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }

    private func applyPendingCalendarExpansionIfNeeded() {
        guard appViewModel.shouldExpandHistoryCalendar else { return }

        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            isStreakCalendarExpanded = true
        }

        appViewModel.shouldExpandHistoryCalendar = false
    }
    
    // MARK: - Exercise Type Filter Bar
    private var workoutTypeFilterBar: some View {
        Picker("Exercise Type", selection: $workoutTypeFilter) {
            ForEach(WorkoutTypeFilter.allCases, id: \.self) { filter in
                Text(filter.rawValue).tag(filter)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: workoutTypeFilter) { _, _ in
            Haptics.selection()
        }
        .padding(.horizontal, 16)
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
                            .scaledFont(size: 17, weight: .semibold)
                            .foregroundColor(.primary)
                        Text(displayedMonth, format: .dateTime.year())
                            .scaledFont(size: 12, weight: .medium)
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
                        .scaledFont(size: 11, weight: .medium)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            
            // Calendar grid with swipe gesture
            let days = calendar.monthGrid(for: displayedMonth)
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
        .appCard(cornerRadius: 14)
    }
    
    private var isCurrentMonth: Bool {
        calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month)
    }
    
    private func navigateMonth(by value: Int) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            displayedMonth = calendar.date(byAdding: .month, value: value, to: displayedMonth) ?? displayedMonth
        }
        // Haptic feedback
        Haptics.tap()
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
        Haptics.tap()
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
                        .strokeBorder(Color.brandColor, lineWidth: 2.5)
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
                        .strokeBorder(Color.brandColor, lineWidth: 1.5)
                        .frame(width: 26, height: 26)
                }
                
                Text("\(calendar.component(.day, from: date))")
                    .scaledFont(size: 13, weight: isToday || isSelected ? .bold : .medium)
                    .foregroundColor(
                        isWorkoutDay ? .white :
                        isToday ? .brandColor :
                        isCurrentMonth ? .primary : .secondary.opacity(0.6)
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
    
    private let appleWorkoutGreen = Color.activityGreen
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Workout type + time
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: workout.icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(appleWorkoutGreen)
                    
                    Text(workout.type)
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundColor(appleWorkoutGreen)
                }
                
                Spacer()
                
                Text(workout.startDate.formattedTime())
                    .scaledFont(size: 13)
                    .foregroundColor(.secondary)
            }
            
            // Duration + Calories + Distance (if applicable)
            HStack(spacing: 16) {
                // Duration
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Text(workout.durationFormatted)
                        .scaledFont(size: 14, weight: .medium)
                        .foregroundColor(.primary)
                }
                
                // Calories
                if workout.calories > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "flame")
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                        Text("\(Int(workout.calories)) cal")
                            .scaledFont(size: 14, weight: .medium)
                            .foregroundColor(.primary)
                    }
                }
                
                // Distance (if applicable)
                if workout.distanceValue > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 12))
                            .foregroundColor(.activityGreen)
                        Text(formatDistance(workout.distanceValue))
                            .scaledFont(size: 14, weight: .medium)
                            .foregroundColor(.primary)
                    }
                }
                
                Spacer()
            }
        }
        .padding(.vertical, 8)
    }
    
    private func formatDistance(_ meters: Double) -> String {
        let km = meters / 1000
        if km >= 1 {
            return String(format: "%.1f km", km)
        }
        return "\(Int(meters)) m"
    }
}

