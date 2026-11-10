import SwiftUI
import Supabase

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
    @Binding var isStreakCalendarExpanded: Bool
    @State private var selectedDate: Date? = nil  // For filtering by specific date from calendar
    
    // Edit / delete state (sheet + alerts are attached by `.logActions`)
    @State private var editingLog: ExerciseLog? = nil
    @State private var logToDelete: ExerciseLog? = nil
    @State private var selectedWorkout: WorkoutSummary? = nil
    
    // Streak across strength logs AND HealthKit workouts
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
        
        // Logged lifts
        do {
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
        
        // Apple Health workouts, when connected
        if healthViewModel.isHealthEnabled && healthViewModel.isAuthorized {
            var healthWorkouts = healthViewModel.recentWorkouts
            
            // Date filter (from calendar selection)
            if let filterDate = selectedDate {
                healthWorkouts = healthWorkouts.filter { 
                    calendar.isDate($0.startDate, inSameDayAs: filterDate)
                }
            }
            
            if !normalizedQuery.isEmpty {
                healthWorkouts = healthWorkouts.filter { $0.activityName.lowercased().contains(normalizedQuery) }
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
    
    /// Readable-as-text category colour for a log's exercise name.
    private func getCategoryColor(for exerciseId: UUID) -> Color {
        appViewModel.categoryTextColor(forExerciseId: exerciseId)
    }

    var body: some View {
        NavigationStack {
            Group {
                if appViewModel.exerciseLogs.isEmpty && healthViewModel.recentWorkouts.isEmpty {
                    emptyStateView
                } else {
                    unifiedHistoryListView
                }
            }
            .appBackground()
            .navigationTitle("History")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.tap()
                        withAnimation(.snappy) { isStreakCalendarExpanded.toggle() }
                    } label: {
                        Label(isStreakCalendarExpanded ? "Hide calendar" : "Show calendar",
                              systemImage: isStreakCalendarExpanded ? "calendar.circle.fill" : "calendar")
                    }
                    .tint(isStreakCalendarExpanded ? Color.brandColor : nil)
                }
            }
            .searchable(text: $searchQuery, placement: .navigationBarDrawer(displayMode: .always), prompt: "Exercises, categories, notes")
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
                await healthViewModel.fetchWorkouts()
            }
            .logActions(editing: $editingLog, deleting: $logToDelete)
            .sheet(item: $selectedWorkout) { workout in
                WorkoutDetailSheet(workout: workout)
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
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
    
    // MARK: - Unified History List (with Streak Calendar)
    private var unifiedHistoryListView: some View {
        // Computed once per render (filtering + grouping is not free)
        let groups = unifiedGroupedHistory
        return List {
            // Date filter indicator (when filtering by a day from the calendar)
            if let filterDate = selectedDate {
                Section {
                    HStack {
                        Image(systemName: "calendar")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.brandColor)
                        
                        Text("Showing: \(filterDate.formattedRelative())")
                            .font(.subheadline.weight(.medium))
                        
                        Spacer()
                        
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                selectedDate = nil
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear date filter")
                    }
                    .padding(.horizontal, 4)
                }
                .listRowBackground(Color.clear)
            }
            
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
                            Button {
                                Haptics.tap()
                                selectedWorkout = workout
                            } label: {
                                HealthWorkoutRow(
                                    workout: workout,
                                    isCoveredByLogs: workout.isStrength
                                        && appViewModel.logDays.contains(Calendar.current.startOfDay(for: workout.startDate))
                                )
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    dayHeader(for: group)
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
                                .font(.body.weight(.semibold))
                                .foregroundColor(.primary)
                            
                            Text(selectedDate != nil 
                                ? "No exercises recorded for \(selectedDate!.formattedRelative())"
                                : "Try adjusting your filters")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                selectedDate = nil
                                searchQuery = ""
                            }
                        } label: {
                            Text("Clear All Filters")
                                .font(.subheadline.weight(.semibold))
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
    
    // MARK: - Day header
    
    /// "Today   5 exercises" on the left, and on the right a capsule naming the kind of day
    /// ("Push day"), tinted with a gradient of the categories trained.
    private func dayHeader(for group: (date: Date, items: [UnifiedHistoryItem])) -> some View {
        var categoryNames: [String] = []         // in order of most logs first
        var exerciseIds = Set<UUID>()
        var workouts: [WorkoutSummary] = []
        var counts: [String: Int] = [:]
        
        for item in group.items {
            switch item {
            case .exerciseLog(let log):
                exerciseIds.insert(log.exerciseId)
                let name = appViewModel.categoryName(forExerciseId: log.exerciseId)
                if !name.isEmpty { counts[name, default: 0] += 1 }
            case .healthWorkout(let workout):
                workouts.append(workout)
            }
        }
        categoryNames = counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map(\.key)
        
        var parts: [String] = []
        if !exerciseIds.isEmpty { parts.append("\(exerciseIds.count) \(exerciseIds.count == 1 ? "exercise" : "exercises")") }
        if !workouts.isEmpty { parts.append("\(workouts.count) \(workouts.count == 1 ? "workout" : "workouts")") }
        
        let label: String? = categoryNames.isEmpty
            ? (workouts.count == 1 ? workouts[0].activityName : nil)
            : DayKind.label(forCategoryNames: categoryNames)
        let tints: [Color] = categoryNames.isEmpty
            ? [.healthWorkout]
            : categoryNames.prefix(4).map { Color.categoryColor(named: $0) }
        
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(group.date.formattedRelative())
                .font(.callout.weight(.semibold))
                .foregroundStyle(.primary)
                .textCase(nil)
            
            Text(parts.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .textCase(nil)
            
            Spacer(minLength: 8)
            
            if let label {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .textCase(nil)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        LinearGradient(
                            colors: tints.count == 1 ? [tints[0].opacity(0.26), tints[0].opacity(0.26)] : tints.map { $0.opacity(0.30) },
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        in: Capsule()
                    )
                    .accessibilityLabel("\(label)")
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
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
                            .font(.body.weight(.semibold))
                            .foregroundColor(.primary)
                        Text(displayedMonth, format: .dateTime.year())
                            .font(.caption.weight(.medium))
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
                        .font(.caption2.weight(.medium))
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
                    .font(.footnote.weight(isToday || isSelected ? .bold : .medium))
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

// MARK: - Health Workout Row (Apple Health workouts in history)
/// Looks different from a logged lift on purpose: a round activity badge on the left,
/// metric chips below, and a small heart marking where it came from.
struct HealthWorkoutRow: View {
    let workout: WorkoutSummary
    /// A watch strength workout on a day you also logged lifts: shown, but not added to training load.
    var isCoveredByLogs = false
    
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: workout.activityIcon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(workout.tint)
                .frame(width: 44, height: 44)
                .background(workout.tint.opacity(0.15), in: Circle())
                .accessibilityHidden(true)
            
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(workout.activityName)
                        .font(.headline)
                    Image(systemName: "heart.fill")
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .accessibilityLabel("From Apple Health")
                    Spacer()
                    Text(workout.startDate.formattedTime())
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                
                HStack(spacing: 14) {
                    metric(workout.durationFormatted, systemImage: "clock")
                    if workout.calories > 0 {
                        metric("\(Int(workout.calories)) cal", systemImage: "flame.fill")
                    }
                    if let distance = workout.distanceFormatted {
                        metric(distance, systemImage: "location.fill")
                    }
                }
                
                if isCoveredByLogs {
                    Text("Not added to training load · you logged lifts this day")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
    
    private func metric(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
    }
}

// MARK: - Workout Detail Sheet (tap an Apple Health workout)
struct WorkoutDetailSheet: View {
    let workout: WorkoutSummary
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: workout.activityIcon)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(workout.tint)
                            .frame(width: 52, height: 52)
                            .background(workout.tint.opacity(0.15), in: Circle())
                            .accessibilityHidden(true)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(workout.activityName)
                                .font(.title3.weight(.semibold))
                            Text(workout.startDate, format: .dateTime.weekday(.wide).month().day().year())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                
                Section {
                    LabeledContent { Text(workout.durationFormatted) } label: { Label("Duration", systemImage: "clock") }
                    if workout.calories > 0 {
                        LabeledContent { Text("\(Int(workout.calories)) kcal") } label: { Label("Active energy", systemImage: "flame.fill") }
                    }
                    if let distance = workout.distanceFormatted {
                        LabeledContent { Text(distance) } label: { Label("Distance", systemImage: "location.fill") }
                    }
                    LabeledContent { Text(workout.startDate.formattedTime()) } label: { Label("Started", systemImage: "play.fill") }
                    LabeledContent { Text(workout.endDate.formattedTime()) } label: { Label("Ended", systemImage: "stop.fill") }
                } footer: {
                    Label(workout.isStrength
                          ? "Imported from Apple Health. Counts toward your streak. It adds to training load only on days you didn't log lifts."
                          : "Imported from Apple Health. Counts toward your streak and training load.",
                          systemImage: "heart.fill")
                        .labelStyle(.titleAndIcon)
                }
            }
            .navigationTitle("Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
