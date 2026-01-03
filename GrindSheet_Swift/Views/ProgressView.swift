import SwiftUI
import Supabase
import Charts

struct ProgressView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel
    @Environment(\.selectedTab) var selectedTab
    
    @State private var selectedCategoryId: UUID?
    @State private var timeframe: AppViewModel.Timeframe = .twoWeeks
    @State private var searchQuery: String = ""
    @State private var chartScrubData: ChartScrubData?
    @State private var isSearchExpanded: Bool = false
    @State private var showActivityPopup: Bool = false
    @State private var showTrainingLoadPopup: Bool = false
    @State private var showStreakCalendar: Bool = false
    @State private var viewMode: DashboardViewMode = .progress
    @State private var dashboardContext: DashboardContext = .strength
    @State private var selectedCardioType: String = "All"
    
    enum DashboardViewMode {
        case progress
        case trainingLoad
    }
    
    enum DashboardContext: String, CaseIterable {
        case strength = "Strength"
        case cardio = "Cardio"
        case health = "Health"
        
        var icon: String {
            switch self {
            case .strength: return "dumbbell.fill"
            case .cardio: return "figure.run"
            case .health: return "heart.fill"
            }
        }
        
        var color: Color {
            switch self {
            case .strength: return .brandTeal
            case .cardio: return Color(hex: "32D74B") // Apple green
            case .health: return Color(hex: "FF2D55") // Apple health red
            }
        }
        
        // Compact label for dropdown button
        var shortLabel: String {
            switch self {
            case .strength: return "💪"
            case .cardio: return "🏃"
            case .health: return "❤️"
            }
        }
    }
    
    @FocusState private var isSearchFocused: Bool
    @Namespace private var searchTransition
    
    // Streak calculation - combines GrindSheet logs AND HealthKit workouts (Apple Watch, etc.)
    var streakInfo: (streak: Int, hasLoggedToday: Bool) {
        let calendar = Calendar.current
        
        // Get dates from GrindSheet exercise logs
        let grindSheetDates = Set(appViewModel.exerciseLogs.map { calendar.startOfDay(for: $0.timestamp) })
        
        // Get dates from HealthKit workouts (Apple Watch, third-party apps, etc.)
        let healthKitDates = healthViewModel.workoutDatesForStreak
        
        // Combine all workout dates
        let allDates = grindSheetDates.union(healthKitDates).sorted(by: >)
        
        guard !allDates.isEmpty else { return (0, false) }
        
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        
        let hasLoggedToday = allDates.contains(today)
        
        // If no log today or yesterday, streak is 0
        guard allDates.contains(today) || allDates.contains(yesterday) else { return (0, false) }
        
        var streak = 0
        var checkDate = hasLoggedToday ? today : yesterday
        
        while allDates.contains(checkDate) {
            streak += 1
            checkDate = calendar.date(byAdding: .day, value: -1, to: checkDate)!
        }
        
        return (streak, hasLoggedToday)
    }
    
    // Filtered exercises based on category
    var filteredExercises: [Exercise] {
        if let categoryId = selectedCategoryId {
            return appViewModel.exercises.filter { $0.categoryId == categoryId }
        }
        return appViewModel.exercises
    }
    
    // Exercise progress items
    var exerciseProgressItems: [ExerciseProgressItem] {
        var items: [ExerciseProgressItem] = []
        
        for exercise in filteredExercises {
            guard let progress = appViewModel.calculateProgress(for: exercise.id) else { continue }
            
            let logs = appViewModel.exerciseLogs
                .filter { $0.exerciseId == exercise.id }
                .sorted { $0.timestamp > $1.timestamp }
            
            guard let lastLog = logs.first else { continue }
            
            // Get mini chart data (last 5 weights)
            let chartData = logs.prefix(5).reversed().map { $0.weight }
            
            // Check if this is a PR
            let isPR = progress.currentWeight == progress.personalRecord &&
                       progress.previousWeight != nil &&
                       progress.currentWeight > (progress.previousWeight ?? 0)
            
            items.append(ExerciseProgressItem(
                exercise: exercise,
                currentWeight: progress.currentWeight,
                percentGain: progress.percentGainFromPrevious,
                isPR: isPR,
                lastLogTimestamp: lastLog.timestamp,
                miniChartData: Array(chartData)
            ))
        }
        
        // Filter by search
        if !searchQuery.isEmpty {
            items = items.filter {
                $0.exercise.name.lowercased().contains(searchQuery.lowercased())
            }
        }
        
        // Sort by most recent
        return items.sorted { $0.lastLogTimestamp > $1.lastLogTimestamp }
    }
    
    // Chart percentage gain - works for both overall progress and category-specific views
    var chartPercentGain: Double? {
        if selectedCategoryId == nil {
            // Overall progress: average the percentage gains across categories
            let chartData = appViewModel.getOverallProgressChartData(timeframe: timeframe)
            guard let lastPoint = chartData.last,
                  let categoryValues = lastPoint.categoryValues else { return nil }
            
            let values = categoryValues.values
            guard !values.isEmpty else { return nil }
            
            return values.reduce(0, +) / Double(values.count)
        } else {
            // Category-specific: calculate average percentage gain from start to end
            let chartData = appViewModel.getCategoryProgressChartData(categoryId: selectedCategoryId!, timeframe: timeframe)
            guard chartData.count >= 2,
                  let firstPoint = chartData.first?.categoryValues,
                  let lastPoint = chartData.last?.categoryValues else { return nil }
            
            var totalGain = 0.0
            var validExercises = 0
            
            for (exerciseName, endWeight) in lastPoint {
                if let startWeight = firstPoint[exerciseName], startWeight > 0 {
                    let percentGain = ((endWeight - startWeight) / startWeight) * 100
                    totalGain += percentGain
                    validExercises += 1
                }
            }
            
            return validExercises > 0 ? totalGain / Double(validExercises) : nil
        }
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    // Header + Chart section - tooltip replaces header when scrubbing
                    VStack(alignment: .leading, spacing: 16) {
                        // Show either the tooltip OR the header (not both stacked)
                        if let scrubData = chartScrubData {
                            scrubTooltipOverlay(scrubData: scrubData)
                                .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                        } else {
                            // Main Header with integrated health indicators
                            headerSection
                                .transition(.opacity)
                        }
                        
                        // Progress Chart (always visible)
                        chartSection
                    }
                    .animation(.easeInOut(duration: 0.2), value: chartScrubData != nil)
                    
                    // MARK: - Mega Island (Category Filter + Feed)
                    megaIslandSection
                }
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemBackground))
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                    // Update health view model with latest exercise logs
                    healthViewModel.updateExerciseLogs(appViewModel.exerciseLogs)
                }
                // Also refresh health data
                await healthViewModel.fetchAllHealthData()
            }
            .task {
                // Fetch health data when view appears
                if healthViewModel.isHealthEnabled && healthViewModel.isAuthorized {
                    await healthViewModel.fetchAllHealthData()
                }
                // Ensure exercise logs are synced for training load
                healthViewModel.updateExerciseLogs(appViewModel.exerciseLogs)
            }
            .onChange(of: appViewModel.exerciseLogs.count) { _, _ in
                // Update training load when exercise logs change
                healthViewModel.updateExerciseLogs(appViewModel.exerciseLogs)
            }
            .sheet(isPresented: $showActivityPopup) {
                ActivityDetailSheet(healthViewModel: healthViewModel)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showTrainingLoadPopup) {
                TrainingLoadDetailSheet(data: healthViewModel.trainingLoad)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showStreakCalendar) {
                StreakCalendarSheet(
                    streak: streakInfo.streak,
                    hasLoggedToday: streakInfo.hasLoggedToday,
                    workoutDates: Set(appViewModel.exerciseLogs.map { Calendar.current.startOfDay(for: $0.timestamp) })
                        .union(healthViewModel.workoutDatesForStreak)
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }

        }
    }
    
    // MARK: - Header Section (Large title + Health indicators)
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: Title + Streak + Health indicators
            HStack(alignment: .center, spacing: 12) {
                // Title - Only tappable toggle in Strength context
                if dashboardContext == .strength {
                    // Tappable Title Toggle (Progress ↔ Training Load)
                    Button {
                        let haptic = UIImpactFeedbackGenerator(style: .light)
                        haptic.impactOccurred()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            viewMode = viewMode == .progress ? .trainingLoad : .progress
                            // Reset category selection when switching to training load
                            if viewMode == .trainingLoad {
                                selectedCategoryId = nil
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(headerTitle)
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(headerTitleColor)
                            
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.secondary)
                                .rotationEffect(.degrees(viewMode == .trainingLoad ? 180 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    // Static title for Cardio/Health (no toggle needed)
                    Text(headerTitle)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(headerTitleColor)
                }
                
                Spacer()
                
                // Health indicators row (only if connected)
                if healthViewModel.isHealthEnabled && healthViewModel.isAuthorized {
                    HStack(spacing: 8) {
                        // Training Load indicator (tappable for details)
                        if healthViewModel.showTrainingLoad && healthViewModel.trainingLoad.currentLoad > 0 {
                            Button {
                                showTrainingLoadPopup = true
                            } label: {
                                TrainingLoadIndicator(data: healthViewModel.trainingLoad)
                            }
                            .buttonStyle(.plain)
                        }
                        
                        // Activity Rings (tappable)
                        if healthViewModel.showActivityRings {
                            Button {
                                showActivityPopup = true
                            } label: {
                                ActivityRingsView(
                                    data: healthViewModel.activityRings,
                                    size: 36,
                                    lineWidth: 4,
                                    showLabels: false
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else if !healthViewModel.isHealthEnabled || !healthViewModel.isAuthorized {
                    // Connect Health button (compact)
                    Button {
                        Task {
                            await healthViewModel.requestAuthorization()
                        }
                    } label: {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 28, height: 28)
                            .background(
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color(hex: "FF2D55"), Color(hex: "FF6B6B")],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                    }
                }
                
                // Streak Badge (tappable - navigates to History tab)
                Button {
                    let haptic = UIImpactFeedbackGenerator(style: .medium)
                    haptic.impactOccurred()
                    selectedTab.wrappedValue = .history
                } label: {
                    StreakBadge(streak: streakInfo.streak, hasLoggedToday: streakInfo.hasLoggedToday)
                }
                .buttonStyle(.plain)
            }
            
            // Bottom row: Subtitle metrics + Timeframe picker
            HStack(alignment: .center) {
                if viewMode == .progress {
                    // Progress mode: show percentage gain
                    if let gain = chartPercentGain {
                        Text(gain.signedPercentage)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                    }
                } else {
                    // Training Load mode: show load level
                    let loadData = healthViewModel.trainingLoad
                    HStack(spacing: 6) {
                        Text(loadData.loadLevel.rawValue)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color(hex: loadData.loadLevel.color))
                        
                        Image(systemName: loadData.trend.icon)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Color(hex: loadData.loadLevel.color))
                    }
                }
                
                Spacer()
                
                // Timeframe picker only for Strength context
                if dashboardContext == .strength {
                    TimeframePicker(selection: $timeframe)
                        .frame(width: 140)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }
    
    // Subtitle content based on context
    private var subtitleContent: some View {
        Group {
            switch dashboardContext {
            case .strength:
                if viewMode == .progress {
                    if let gain = chartPercentGain {
                        Text(gain.signedPercentage)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                    }
                } else {
                    let loadData = healthViewModel.trainingLoad
                    HStack(spacing: 6) {
                        Text(loadData.loadLevel.rawValue)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color(hex: loadData.loadLevel.color))
                        
                        Image(systemName: loadData.trend.icon)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Color(hex: loadData.loadLevel.color))
                    }
                }
                
            case .cardio:
                let count = healthViewModel.recentWorkouts.count
                Text("\(count) workout\(count == 1 ? "" : "s") this week")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
                
            case .health:
                let rings = healthViewModel.activityRings
                Text("\(Int(rings.moveCalories)) cal • \(rings.exerciseMinutes) min today")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
    }
    
    // Dynamic header title based on context, view mode, and category selection
    private var headerTitle: String {
        switch dashboardContext {
        case .strength:
            if viewMode == .trainingLoad {
                return "Training Load"
            }
            if let categoryId = selectedCategoryId,
               let category = appViewModel.categories.first(where: { $0.id == categoryId }) {
                return "\(category.name) Progress"
            }
            return "Strength Progress"
            
        case .cardio:
            if selectedCardioType == "All" {
                return "Cardio Overview"
            }
            return "\(selectedCardioType) Workouts"
            
        case .health:
            return "Health Metrics"
        }
    }
    
    // Dynamic header title color
    private var headerTitleColor: Color {
        switch dashboardContext {
        case .strength:
            if viewMode == .trainingLoad {
                return Color(hex: healthViewModel.trainingLoad.loadLevel.color)
            }
            if let categoryId = selectedCategoryId {
                let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
                return Color.categoryColor(for: index)
            }
            return .brandTeal
            
        case .cardio:
            return DashboardContext.cardio.color
            
        case .health:
            return DashboardContext.health.color
        }
    }
    
    // MARK: - Mega Island Section (Category Filter + Feed unified)
    private var megaIslandSection: some View {
        VStack(spacing: 0) {
            // Category filter bar at the top of island
            categoryFilterBar
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 12)
            
            // Content feed below (seamlessly connected)
            integratedFeedContent
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color(UIColor.separator).opacity(0.15), lineWidth: 0.5)
        )
        .padding(.horizontal, 16)
    }
    
    // MARK: - Category Filter Bar (for mega island)
    private var categoryFilterBar: some View {
        ZStack {
            if !isSearchExpanded {
                // Normal mode: context dropdown + filters + search button
                HStack(spacing: 10) {
                    // Context Dropdown Menu - Compact icon-based button
                    Menu {
                        ForEach(DashboardContext.allCases, id: \.self) { context in
                            Button {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    dashboardContext = context
                                    // Reset filters when switching context
                                    selectedCategoryId = nil
                                    selectedCardioType = "All"
                                    searchQuery = ""
                                    // Switch to appropriate view mode
                                    if context != .strength {
                                        viewMode = .progress // Reset to progress when leaving strength
                                    }
                                }
                            } label: {
                                Label {
                                    Text(context.rawValue)
                                } icon: {
                                    Image(systemName: context.icon)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: dashboardContext.icon)
                                .font(.system(size: 15, weight: .semibold))
                            
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundColor(dashboardContext.color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(dashboardContext.color.opacity(0.15))
                        )
                    }
                    .buttonStyle(.plain)
                    
                    // Divider
                    Rectangle()
                        .fill(Color(UIColor.separator).opacity(0.5))
                        .frame(width: 1, height: 24)
                    
                    // Context-specific filters
                    if dashboardContext == .strength {
                        // Strength: Category picker
                        let categoryItems: [ScrollableSegmentPicker<UUID>.SegmentItem] = appViewModel.categories.enumerated().map { index, category in
                            ScrollableSegmentPicker<UUID>.SegmentItem(
                                id: category.id,
                                title: category.name,
                                color: Color.categoryColor(for: index)
                            )
                        }
                        
                        ScrollableSegmentPicker<UUID>(
                            items: categoryItems,
                            selection: $selectedCategoryId,
                            showAllOption: true,
                            allOptionTitle: "All",
                            showBackground: false
                        )
                        .accessibilityLabel("Category filter")
                        .accessibilityHint("Select a category to filter exercises")
                    } else if dashboardContext == .cardio {
                        // Cardio: Workout type pills - NOW FUNCTIONAL
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(["All", "Run", "Walk", "Cycle", "Swim", "HIIT"], id: \.self) { type in
                                    Button {
                                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                            selectedCardioType = type
                                        }
                                    } label: {
                                        Text(type)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundColor(selectedCardioType == type ? .white : .secondary)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 7)
                                            .background(
                                                Capsule()
                                                    .fill(selectedCardioType == type ? dashboardContext.color : Color(UIColor.tertiarySystemFill))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    } else {
                        // Health: simplified (no filters needed)
                        Text("Today's Metrics")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer(minLength: 8)
                    
                    // Search button (only for strength context)
                    if dashboardContext == .strength {
                        Button {
                            let haptic = UIImpactFeedbackGenerator(style: .medium)
                            haptic.impactOccurred()
                            
                            withAnimation(.smooth(duration: 0.45, extraBounce: 0.06)) {
                                isSearchExpanded = true
                            }
                            
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                isSearchFocused = true
                            }
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.secondary)
                                .frame(width: 36, height: 36)
                                .background(
                                    Circle()
                                        .fill(Color(UIColor.tertiarySystemFill))
                                )
                                .contentShape(Circle())
                        }
                        .buttonStyle(ScaleButtonStyle(scale: 0.92))
                        .accessibilityLabel("Search exercises")
                    }
                }
                .transition(.scale(scale: 0.96).combined(with: .opacity))
            } else {
                // Search mode
                HStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                            .font(.system(size: 16, weight: .medium))
                        
                        TextField("Search exercises...", text: $searchQuery)
                            .focused($isSearchFocused)
                            .submitLabel(.search)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        
                        if !searchQuery.isEmpty {
                            Button {
                                let haptic = UIImpactFeedbackGenerator(style: .light)
                                haptic.impactOccurred()
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                                    .font(.system(size: 16))
                                    .symbolRenderingMode(.hierarchical)
                            }
                            .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        Capsule()
                            .fill(Color(UIColor.tertiarySystemFill))
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
                    )
                    
                    Button("Cancel") {
                        let haptic = UIImpactFeedbackGenerator(style: .light)
                        haptic.impactOccurred()
                        
                        withAnimation(.smooth(duration: 0.45, extraBounce: 0.06)) {
                            isSearchExpanded = false
                            searchQuery = ""
                        }
                        isSearchFocused = false
                    }
                    .foregroundStyle(Color.accentColor)
                    .font(.system(size: 16, weight: .semibold))
                    .buttonStyle(ScaleButtonStyle())
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                .transition(.scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.35, extraBounce: 0.05), value: isSearchExpanded)
        .animation(.smooth(duration: 0.25), value: searchQuery.isEmpty)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: dashboardContext)
    }
    
    // MARK: - Integrated Feed Content (for mega island)
    private var integratedFeedContent: some View {
        VStack(spacing: 10) {
            switch dashboardContext {
            case .strength:
                strengthFeedContent
            case .cardio:
                cardioFeedContent
            case .health:
                healthFeedContent
            }
        }
    }
    
    // MARK: - Strength Feed Content
    private var strengthFeedContent: some View {
        Group {
            if exerciseProgressItems.isEmpty {
                EmptyStateView(
                    icon: searchQuery.isEmpty ? "dumbbell.fill" : "magnifyingglass",
                    title: searchQuery.isEmpty ? "No Progress Data Yet" : "No Results",
                    message: searchQuery.isEmpty ?
                        "Start logging your workouts to see progress!" :
                        "No exercises match \"\(searchQuery)\""
                )
                .padding(.vertical, 40)
            } else {
                let feedItems = buildIntegratedFeed()
                
                ForEach(feedItems) { item in
                    switch item {
                    case .exercise(let exerciseItem):
                        let categoryIndex = appViewModel.categories.firstIndex { $0.id == exerciseItem.exercise.categoryId } ?? 0
                        let color = Color.categoryColor(for: categoryIndex)
                        
                        NavigationLink(destination: ExerciseSpecificView(exercise: exerciseItem.exercise)) {
                            ExerciseCardIsland(
                                exerciseName: exerciseItem.exercise.name,
                                weight: exerciseItem.currentWeight,
                                categoryColor: color,
                                percentGain: exerciseItem.percentGain,
                                isPR: exerciseItem.isPR,
                                timestamp: exerciseItem.lastLogTimestamp,
                                miniChartData: exerciseItem.miniChartData.isEmpty ? nil : exerciseItem.miniChartData
                            )
                        }
                        .buttonStyle(.plain)
                        
                    case .healthMetric(let type, let value, let subtitle):
                        HealthMetricCardIsland(type: type, value: value, subtitle: subtitle)
                        
                    case .workout(let workout):
                        WorkoutRowIsland(workout: workout)
                        
                    case .trainingLoad(let data):
                        TrainingLoadCard(data: data)
                    }
                }
            }
        }
    }
    
    // MARK: - Cardio Feed Content
    private var cardioFeedContent: some View {
        Group {
            let workouts = healthViewModel.recentWorkouts
            
            if workouts.isEmpty {
                EmptyStateView(
                    icon: "figure.run",
                    title: "No Cardio Data",
                    message: "Connect Apple Health to see your workouts"
                )
                .padding(.vertical, 40)
            } else {
                ForEach(workouts) { workout in
                    CardioWorkoutCard(workout: workout)
                }
            }
        }
    }
    
    // MARK: - Health Feed Content
    private var healthFeedContent: some View {
        VStack(spacing: 12) {
            // Activity Summary
            if healthViewModel.isAuthorized {
                let rings = healthViewModel.activityRings
                
                // Activity Rings summary card
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Activity")
                            .font(.system(size: 16, weight: .semibold))
                        Spacer()
                        Text("Today")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                    
                    HStack(spacing: 20) {
                        ActivityRingsView(
                            data: rings,
                            size: 80,
                            lineWidth: 10,
                            showLabels: false
                        )
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HealthMetricRow(
                                label: "Move",
                                value: "\(Int(rings.moveCalories))",
                                unit: "cal",
                                color: Color(hex: "FF2D55")
                            )
                            HealthMetricRow(
                                label: "Exercise",
                                value: "\(rings.exerciseMinutes)",
                                unit: "min",
                                color: Color(hex: "32D74B")
                            )
                            HealthMetricRow(
                                label: "Stand",
                                value: "\(rings.standHours)",
                                unit: "hrs",
                                color: Color(hex: "00D4FF")
                            )
                        }
                    }
                }
                .padding(16)
                .background(Color(UIColor.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                
                // Today's metrics
                let todayMetrics = healthViewModel.todayMetrics
                
                if todayMetrics.steps > 0 || todayMetrics.distance > 0 {
                    HStack(spacing: 12) {
                        HealthMetricCardIsland(
                            type: .steps,
                            value: todayMetrics.steps,
                            subtitle: "steps"
                        )
                        
                        HealthMetricCardIsland(
                            type: .distance,
                            value: todayMetrics.distance,
                            subtitle: String(format: "%.1f mi", todayMetrics.distance / 1609.34)
                        )
                    }
                }
            } else {
                EmptyStateView(
                    icon: "heart.fill",
                    title: "Connect Apple Health",
                    message: "View your activity, steps, and more"
                )
                .padding(.vertical, 40)
            }
        }
    }
    
    // Helper to check if we have health data to show
    private var hasHealthData: Bool {
        guard healthViewModel.isHealthEnabled && healthViewModel.isAuthorized else { return false }
        return healthViewModel.todayMetrics.steps > 0 ||
               healthViewModel.todayMetrics.heartRate > 0 ||
               healthViewModel.todayMetrics.sleepHours > 0 ||
               !healthViewModel.todayWorkouts.isEmpty ||
               healthViewModel.trainingLoad.currentLoad > 0
    }
    
    // Build an integrated feed mixing health and exercise data
    private func buildIntegratedFeed() -> [IntegratedFeedItem] {
        var items: [IntegratedFeedItem] = []
        
        // Add exercise items
        for exerciseItem in exerciseProgressItems {
            items.append(.exercise(exerciseItem))
        }
        
        // If health is enabled, intersperse health data (but NOT training load - it's in header now)
        if healthViewModel.isHealthEnabled && healthViewModel.isAuthorized {
            // Add health metrics in pairs
            var healthMetrics: [IntegratedFeedItem] = []
            
            if healthViewModel.todayMetrics.heartRate > 0 {
                let subtitle = healthViewModel.todayMetrics.restingHeartRate > 0 ?
                    "Resting: \(Int(healthViewModel.todayMetrics.restingHeartRate))" : nil
                healthMetrics.append(.healthMetric(.heartRate, healthViewModel.todayMetrics.heartRate, subtitle))
            }
            
            if healthViewModel.todayMetrics.sleepHours > 0 {
                healthMetrics.append(.healthMetric(.sleep, healthViewModel.todayMetrics.sleepHours, nil))
            }
            
            if healthViewModel.todayMetrics.distance > 0 {
                healthMetrics.append(.healthMetric(.distance, healthViewModel.todayMetrics.distance, nil))
            }
            
            // Insert health metrics after position 3 (or end)
            let healthInsertIndex = min(3, items.count)
            for (offset, metric) in healthMetrics.enumerated() {
                items.insert(metric, at: min(healthInsertIndex + offset, items.count))
            }
            
            // Add today's workouts near the end
            for workout in healthViewModel.todayWorkouts {
                items.append(.workout(workout))
            }
        }
        
        return items
    }
    
    // MARK: - Scrub Tooltip Overlay
    private func scrubTooltipOverlay(scrubData: ChartScrubData) -> some View {
        let isOverallView = selectedCategoryId == nil
        
        // Determine which series to show in tooltip
        let activeValues: [(key: String, value: Double)] = {
            if isOverallView {
                // Overall view: show ALL categories (not just ones logged on this date)
                return scrubData.values.sorted(by: { $0.key < $1.key })
            } else {
                // Category view: only show exercises actually logged on this date
                if let activeSeries = scrubData.activeSeriesOnDate {
                    return scrubData.values
                        .filter { activeSeries.contains($0.key) }
                        .sorted(by: { $0.key < $1.key })
                } else {
                    // Fallback if no active series info
                    return scrubData.values.filter { $0.value > 0 }.sorted(by: { $0.key < $1.key })
                }
            }
        }()
        
        // Get category color for title when in category view
        let categoryTitleColor: Color = {
            if let categoryId = selectedCategoryId,
               let index = appViewModel.categories.firstIndex(where: { $0.id == categoryId }) {
                return Color.categoryColor(for: index)
            }
            return .primary
        }()
        
        return VStack(alignment: .leading, spacing: isOverallView ? 12 : 10) {
            // Top row: Date + Percentage gain
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Progress on")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(scrubData.date, format: .dateTime.month(.abbreviated).day())
                        .font(.system(size: isOverallView ? 28 : 24, weight: .bold))
                        .foregroundColor(isOverallView ? .primary : categoryTitleColor)
                }
                
                Spacer()
                
                if let gain = scrubData.percentageGain {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Avg Gain")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(gain.signedPercentage)
                            .font(.system(size: isOverallView ? 24 : 20, weight: .bold, design: .rounded))
                            .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                    }
                }
            }
            
            // Divider
            Rectangle()
                .fill(Color(UIColor.separator))
                .frame(height: 0.5)
                .padding(.vertical, 4)
            
            // Series values - consistent chip design for both views
            let columns = [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ]
            
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(activeValues, id: \.key) { series, value in
                    let seriesColor = colorForSeries(series)
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(series)
                                .font(.caption2)
                                .fontWeight(.medium)
                                .foregroundColor(seriesColor)
                                .lineLimit(1)
                            Text(isOverallView ? "\(value, specifier: "%.1f")%" : "\(value, specifier: "%.0f") lbs")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                        }
                        
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(seriesColor.opacity(0.12))
                    )
                }
            }
        }
        .padding(isOverallView ? 20 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.systemBackground))
                .shadow(color: .black.opacity(0.08), radius: 16, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
        )
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
    
    // Helper to get color for a series name
    private func colorForSeries(_ series: String) -> Color {
        if selectedCategoryId == nil {
            // Overall progress: series are category names
            if let index = appViewModel.categories.firstIndex(where: { $0.name == series }) {
                return Color.categoryColor(for: index)
            }
        } else {
            // Category-specific: series are exercise names
            let categoryExercises = appViewModel.exercises.filter { $0.categoryId == selectedCategoryId }
            if let index = categoryExercises.firstIndex(where: { $0.name == series }) {
                return Color.exerciseColor(for: index)
            }
        }
        return .primary
    }
    
    // MARK: - Chart Section
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Chart is context-aware
            switch dashboardContext {
            case .strength:
                // Strength: Show progress or training load chart
                if viewMode == .trainingLoad {
                    trainingLoadChart
                } else {
                    progressChartContent
                }
                
            case .cardio:
                // Cardio: Show a cardio-specific summary (weekly stats)
                cardioWeeklyChart
                
            case .health:
                // Health: No chart, metrics shown in feed
                EmptyView()
            }
        }
    }
    
    // MARK: - Cardio Weekly Chart
    private var cardioWeeklyChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            let workouts = healthViewModel.recentWorkouts
            let totalDuration = workouts.reduce(0) { $0 + $1.duration }
            let totalCalories = workouts.reduce(0) { $0 + $1.calories }
            
            // Weekly summary stats
            HStack(spacing: 16) {
                CardioStatPill(
                    icon: "figure.run",
                    value: "\(workouts.count)",
                    label: "workouts",
                    color: DashboardContext.cardio.color
                )
                
                CardioStatPill(
                    icon: "clock",
                    value: formatMinutes(totalDuration / 60),
                    label: "total",
                    color: DashboardContext.cardio.color
                )
                
                CardioStatPill(
                    icon: "flame",
                    value: "\(Int(totalCalories))",
                    label: "cal",
                    color: DashboardContext.cardio.color
                )
            }
            .padding(.vertical, 16)
        }
    }
    
    private func formatMinutes(_ minutes: TimeInterval) -> String {
        let mins = Int(minutes)
        if mins >= 60 {
            return "\(mins / 60)h \(mins % 60)m"
        }
        return "\(mins)m"
    }
    
    // MARK: - Progress Chart Content
    private var progressChartContent: some View {
        Group {
            let chartData = selectedCategoryId == nil ?
                appViewModel.getOverallProgressChartData(timeframe: timeframe) :
                appViewModel.getCategoryProgressChartData(categoryId: selectedCategoryId!, timeframe: timeframe)
            
            // Colors: for overall progress, use category colors; for category-specific, use exercise colors
            let chartColors: [String: Color] = {
                if selectedCategoryId == nil {
                    // Overall progress: one line per category
                    return Dictionary(uniqueKeysWithValues:
                        appViewModel.categories.enumerated().map { ($0.element.name, Color.categoryColor(for: $0.offset)) }
                    )
                } else {
                    // Category-specific: one line per exercise in the category
                    let categoryExercises = appViewModel.exercises.filter { $0.categoryId == selectedCategoryId }
                    return Dictionary(uniqueKeysWithValues:
                        categoryExercises.enumerated().map { ($0.element.name, Color.exerciseColor(for: $0.offset)) }
                    )
                }
            }()
            
            if chartData.isEmpty {
                EmptyStateView(
                    icon: "chart.line.uptrend.xyaxis",
                    title: "No Data Yet",
                    message: "Start logging workouts to see your progress chart!"
                )
                .padding(.horizontal, 20)
            } else {
                ProgressChart(
                    data: chartData,
                    yAxisLabel: selectedCategoryId == nil ? "Gain %" : "Weight (lbs)",
                    isPercentage: selectedCategoryId == nil,
                    categoryColors: chartColors,
                    isOverallView: selectedCategoryId == nil,
                    scrubData: $chartScrubData
                )
                .frame(height: 240)
                .padding(.vertical, 16)
            }
        }
    }
    
    // MARK: - Training Load Chart
    private var trainingLoadChart: some View {
        let loadHistory = healthViewModel.trainingLoad.dailyLoadHistory
        
        return Group {
            if loadHistory.isEmpty {
                EmptyStateView(
                    icon: "chart.bar.fill",
                    title: "No Training Data",
                    message: "Log workouts to see your training load over time"
                )
                .padding(.horizontal, 20)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    // Stacked bar chart for daily load
                    Chart {
                        ForEach(loadHistory) { day in
                            // Strength load (bottom)
                            BarMark(
                                x: .value("Date", day.date, unit: .day),
                                y: .value("Load", day.strengthLoad)
                            )
                            .foregroundStyle(Color.brandTeal.gradient)
                            
                            // Cardio load (stacked on top)
                            BarMark(
                                x: .value("Date", day.date, unit: .day),
                                y: .value("Load", day.cardioLoad)
                            )
                            .foregroundStyle(Color(hex: "32D74B").gradient)
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading)
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day, count: 3)) { value in
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        }
                    }
                    .frame(height: 200)
                    
                    // Legend
                    HStack(spacing: 16) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.brandTeal)
                                .frame(width: 10, height: 10)
                            Text("Strength")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: "32D74B"))
                                .frame(width: 10, height: 10)
                            Text("Cardio")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.leading, 8)
                }
                .padding(.vertical, 16)
            }
        }
    }
}

// MARK: - Integrated Feed Item
enum IntegratedFeedItem: Identifiable {
    case exercise(ExerciseProgressItem)
    case healthMetric(HealthMetricType, Double, String?)
    case workout(WorkoutSummary)
    case trainingLoad(TrainingLoadData)
    
    var id: String {
        switch self {
        case .exercise(let item): return "exercise-\(item.id)"
        case .healthMetric(let type, _, _): return "health-\(type.rawValue)"
        case .workout(let workout): return "workout-\(workout.id)"
        case .trainingLoad: return "training-load"
        }
    }
}

// MARK: - Training Load Indicator (Compact for header)
struct TrainingLoadIndicator: View {
    let data: TrainingLoadData
    
    var body: some View {
        HStack(spacing: 6) {
            // Trend icon above progress bar
            VStack(spacing: 3) {
                Image(systemName: data.trend.icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Color(hex: data.loadLevel.color))
                
                // Mini progress bar
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(UIColor.tertiarySystemFill))
                        .frame(width: 28, height: 6)
                    
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(hex: data.loadLevel.color))
                        .frame(width: 28 * min(data.currentLoad / 100, 1.0), height: 6)
                }
            }
            
            Text("\(Int(data.currentLoad))")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(Color(hex: data.loadLevel.color))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(.ultraThinMaterial)
        )
        .overlay(
            Capsule()
                .strokeBorder(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
        )
    }
}

// MARK: - Activity Detail Sheet
struct ActivityDetailSheet: View {
    @ObservedObject var healthViewModel: HealthViewModel
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Large Activity Rings
                    ActivityRingsCard(data: healthViewModel.activityRings)
                    
                    // Health Metrics Grid
                    let columns = [
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)
                    ]
                    
                    LazyVGrid(columns: columns, spacing: 12) {
                        if healthViewModel.todayMetrics.steps > 0 {
                            HealthMetricCard(
                                type: .steps,
                                value: healthViewModel.todayMetrics.steps
                            )
                        }
                        
                        if healthViewModel.todayMetrics.heartRate > 0 {
                            HealthMetricCard(
                                type: .heartRate,
                                value: healthViewModel.todayMetrics.heartRate,
                                subtitle: healthViewModel.todayMetrics.restingHeartRate > 0 ?
                                    "Resting: \(Int(healthViewModel.todayMetrics.restingHeartRate))" : nil
                            )
                        }
                        
                        if healthViewModel.todayMetrics.sleepHours > 0 {
                            HealthMetricCard(
                                type: .sleep,
                                value: healthViewModel.todayMetrics.sleepHours
                            )
                        }
                        
                        if healthViewModel.todayMetrics.distance > 0 {
                            HealthMetricCard(
                                type: .distance,
                                value: healthViewModel.todayMetrics.distance
                            )
                        }
                    }
                    
                    // Today's Workouts
                    if !healthViewModel.todayWorkouts.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Today's Workouts")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.primary)
                            
                            ForEach(healthViewModel.todayWorkouts) { workout in
                                WorkoutRow(workout: workout)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Today's Activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationBackground(.regularMaterial)
    }
}

// MARK: - Training Load Detail Sheet
struct TrainingLoadDetailSheet: View {
    let data: TrainingLoadData
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Main Training Load Card
                    TrainingLoadCard(data: data)
                    
                    // Source Breakdown
                    if data.strengthLoadContribution > 0 || data.weeklyWorkouts > 0 {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Load Sources")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.primary)
                            
                            // Visual breakdown
                            HStack(spacing: 16) {
                                // Strength contribution
                                VStack(spacing: 8) {
                                    ZStack {
                                        Circle()
                                            .stroke(Color.brandTeal.opacity(0.2), lineWidth: 8)
                                            .frame(width: 80, height: 80)
                                        
                                        Circle()
                                            .trim(from: 0, to: data.strengthLoadContribution / 100)
                                            .stroke(Color.brandTeal, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                                            .frame(width: 80, height: 80)
                                            .rotationEffect(.degrees(-90))
                                        
                                        VStack(spacing: 0) {
                                            Image(systemName: "dumbbell.fill")
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundColor(Color.brandTeal)
                                            Text("\(Int(data.strengthLoadContribution))%")
                                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                        }
                                    }
                                    
                                    Text("Strength")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                                
                                Spacer()
                                
                                // Cardio/HealthKit contribution
                                VStack(spacing: 8) {
                                    ZStack {
                                        Circle()
                                            .stroke(Color(hex: "32D74B").opacity(0.2), lineWidth: 8)
                                            .frame(width: 80, height: 80)
                                        
                                        Circle()
                                            .trim(from: 0, to: (100 - data.strengthLoadContribution) / 100)
                                            .stroke(Color(hex: "32D74B"), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                                            .frame(width: 80, height: 80)
                                            .rotationEffect(.degrees(-90))
                                        
                                        VStack(spacing: 0) {
                                            Image(systemName: "heart.fill")
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundColor(Color(hex: "32D74B"))
                                            Text("\(Int(100 - data.strengthLoadContribution))%")
                                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                        }
                                    }
                                    
                                    Text("Cardio")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(.regularMaterial)
                        )
                    }
                    
                    // Training Load History Chart
                    if !data.dailyLoadHistory.isEmpty {
                        TrainingLoadHistoryChart(history: data.dailyLoadHistory)
                    }
                    
                    // Explanation
                    VStack(alignment: .leading, spacing: 12) {
                        Text("About Training Load")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text("Training load combines your strength training from GrindSheet with cardio from Apple Health. It considers workout volume, frequency, intensity, and exercise variety.")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                        
                        // Note about data sources
                        VStack(alignment: .leading, spacing: 8) {
                            dataSourceRow(
                                icon: "dumbbell.fill",
                                title: "GrindSheet",
                                description: "Exercise details, weights, volume",
                                color: "00DDC4" // brandTeal
                            )
                            dataSourceRow(
                                icon: "applewatch",
                                title: "Apple Watch",
                                description: "Duration, calories, heart rate",
                                color: "32D74B" // Apple green
                            )
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color(UIColor.tertiarySystemFill))
                        )
                        .padding(.top, 4)
                        
                        // How it's calculated
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Strength Training Factors:")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.primary)
                            
                            factorRow(icon: "scalemass.fill", text: "Volume: Total weight lifted (GrindSheet)", color: "FF9500")
                            factorRow(icon: "calendar", text: "Frequency: Training days per week", color: "FF9500")
                            factorRow(icon: "square.grid.2x2.fill", text: "Variety: Different exercises logged", color: "FF9500")
                            factorRow(icon: "flame.fill", text: "Effort: Duration & calories (Watch)", color: "FF9500")
                        }
                        .padding(.top, 4)
                        
                        // Load level guide
                        Text("Load Levels:")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.primary)
                            .padding(.top, 8)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            loadLevelRow(level: "Very Low", range: "0-20", color: "4A90D9", description: "Light activity, good for recovery")
                            loadLevelRow(level: "Low", range: "20-40", color: "34C759", description: "Moderate activity level")
                            loadLevelRow(level: "Moderate", range: "40-60", color: "FFD60A", description: "Balanced training")
                            loadLevelRow(level: "High", range: "60-80", color: "FF9500", description: "Intense training period")
                            loadLevelRow(level: "Very High", range: "80+", color: "FF3B30", description: "Consider extra recovery")
                        }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.regularMaterial)
                    )
                }
                .padding(20)
            }
            .navigationTitle("Training Load")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationBackground(.regularMaterial)
    }
    
    private func factorRow(icon: String, text: String, color: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Color(hex: color))
                .frame(width: 16)
            
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
        }
    }
    
    private func dataSourceRow(icon: String, title: String, description: String, color: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color(hex: color))
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)
                Text(description)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
    }
    
    private func loadLevelRow(level: String, range: String, color: String, description: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: color))
                .frame(width: 4, height: 32)
            
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(level)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                    Text("(\(range))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
                Text(description)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
    }
}

// MARK: - Training Load History Chart
struct TrainingLoadHistoryChart: View {
    let history: [TrainingLoadData.DailyLoad]
    
    private let calendar = Calendar.current
    
    // Calculate max load for scaling
    private var maxLoad: Double {
        max(history.map { $0.totalLoad }.max() ?? 1, 1)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Text("Load History")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.primary)
                
                Spacer()
                
                Text("Last 14 days")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            
            // Chart
            if #available(iOS 16.0, *) {
                Chart {
                    ForEach(history) { day in
                        // Strength bars
                        BarMark(
                            x: .value("Date", day.date, unit: .day),
                            y: .value("Load", day.strengthLoad)
                        )
                        .foregroundStyle(Color(hex: "FF9500").gradient)
                        .cornerRadius(3)
                        
                        // Cardio bars stacked on top
                        BarMark(
                            x: .value("Date", day.date, unit: .day),
                            y: .value("Load", day.cardioLoad)
                        )
                        .foregroundStyle(Color(hex: "34C759").gradient)
                        .cornerRadius(3)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 2)) { value in
                        if let date = value.as(Date.self) {
                            AxisValueLabel {
                                Text(date, format: .dateTime.day())
                                    .font(.system(size: 10))
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisValueLabel {
                            if let load = value.as(Double.self) {
                                Text("\(Int(load))")
                                    .font(.system(size: 10))
                            }
                        }
                    }
                }
                .frame(height: 160)
            } else {
                // Fallback for older iOS - simple bar chart
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(history) { day in
                        VStack(spacing: 2) {
                            // Stacked bars
                            VStack(spacing: 0) {
                                // Cardio (top)
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color(hex: "34C759"))
                                    .frame(height: max(CGFloat(day.cardioLoad / maxLoad) * 100, 0))
                                
                                // Strength (bottom)
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color(hex: "FF9500"))
                                    .frame(height: max(CGFloat(day.strengthLoad / maxLoad) * 100, day.strengthLoad > 0 ? 4 : 0))
                            }
                            .frame(maxHeight: 120)
                            
                            // Day label (only every 2 days)
                            if history.firstIndex(where: { $0.id == day.id })! % 2 == 0 {
                                Text(day.date, format: .dateTime.day())
                                    .font(.system(size: 8))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 140)
            }
            
            // Legend
            HStack(spacing: 16) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(hex: "FF9500"))
                        .frame(width: 12, height: 12)
                    Text("Strength")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(hex: "34C759"))
                        .frame(width: 12, height: 12)
                    Text("Cardio")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        )
    }
}

// MARK: - Streak Calendar Sheet
struct StreakCalendarSheet: View {
    let streak: Int
    let hasLoggedToday: Bool
    let workoutDates: Set<Date>
    
    @Environment(\.dismiss) private var dismiss
    @State private var displayedMonth: Date = Date()
    
    private let calendar = Calendar.current
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Streak Hero
                    streakHeroSection
                    
                    // Calendar
                    calendarSection
                    
                    // Stats
                    statsSection
                }
                .padding(20)
            }
            .navigationTitle("Workout Streak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationBackground(.regularMaterial)
    }
    
    // MARK: - Streak Hero
    private var streakHeroSection: some View {
        VStack(spacing: 12) {
            // Large flame with glow
            ZStack {
                // Glow effect
                if streak > 0 && hasLoggedToday {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 80))
                        .foregroundStyle(
                            LinearGradient(colors: [.orange, .red], startPoint: .bottom, endPoint: .top)
                        )
                        .blur(radius: 20)
                        .opacity(0.6)
                }
                
                Image(systemName: "flame.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(
                        streak > 0 && hasLoggedToday ?
                        LinearGradient(colors: [.orange, .red], startPoint: .bottom, endPoint: .top) :
                        LinearGradient(colors: [.gray.opacity(0.5), .gray], startPoint: .bottom, endPoint: .top)
                    )
            }
            
            // Streak count
            Text("\(streak)")
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .foregroundColor(streak > 0 && hasLoggedToday ? .primary : .secondary)
            
            Text(streak == 1 ? "Day Streak" : "Day Streak")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(.secondary)
            
            // Status message
            if hasLoggedToday {
                Label("You've logged today!", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.green)
            } else if streak > 0 {
                Label("Log today to keep your streak!", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.orange)
            }
        }
        .padding(.vertical, 16)
    }
    
    // MARK: - Calendar Section
    private var calendarSection: some View {
        VStack(spacing: 16) {
            // Month navigation
            HStack {
                Button {
                    withAnimation(.snappy) {
                        displayedMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.accentColor)
                        .frame(width: 44, height: 44)
                }
                
                Spacer()
                
                Text(displayedMonth, format: .dateTime.month(.wide).year())
                    .font(.system(size: 17, weight: .semibold))
                
                Spacer()
                
                Button {
                    withAnimation(.snappy) {
                        displayedMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.accentColor)
                        .frame(width: 44, height: 44)
                }
                .disabled(calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month))
                .opacity(calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month) ? 0.3 : 1)
            }
            
            // Day headers
            let daySymbols = calendar.veryShortWeekdaySymbols
            HStack(spacing: 0) {
                ForEach(daySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            
            // Calendar grid
            let days = generateMonthDays()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 8) {
                ForEach(days, id: \.self) { date in
                    if let date = date {
                        CalendarDayCell(
                            date: date,
                            isWorkoutDay: workoutDates.contains(calendar.startOfDay(for: date)),
                            isToday: calendar.isDateInToday(date),
                            isCurrentMonth: calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month)
                        )
                    } else {
                        Color.clear
                            .frame(height: 40)
                    }
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        )
    }
    
    // MARK: - Stats Section
    private var statsSection: some View {
        let thisMonth = workoutDates.filter { calendar.isDate($0, equalTo: Date(), toGranularity: .month) }.count
        let lastMonth = workoutDates.filter {
            guard let lastMonthDate = calendar.date(byAdding: .month, value: -1, to: Date()) else { return false }
            return calendar.isDate($0, equalTo: lastMonthDate, toGranularity: .month)
        }.count
        let totalWorkouts = workoutDates.count
        
        return HStack(spacing: 12) {
            StatBox(value: "\(thisMonth)", label: "This Month", color: .blue)
            StatBox(value: "\(lastMonth)", label: "Last Month", color: .purple)
            StatBox(value: "\(totalWorkouts)", label: "Total", color: .green)
        }
    }
    
    // Generate days for the displayed month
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
        
        // Pad to complete the last week
        while days.count % 7 != 0 {
            days.append(nil)
        }
        
        return days
    }
}

// MARK: - Calendar Day Cell
struct CalendarDayCell: View {
    let date: Date
    let isWorkoutDay: Bool
    let isToday: Bool
    let isCurrentMonth: Bool
    
    private let calendar = Calendar.current
    
    var body: some View {
        ZStack {
            // Background for workout days
            if isWorkoutDay {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.orange.opacity(0.8), Color.red.opacity(0.8)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 36, height: 36)
            }
            
            // Today indicator
            if isToday && !isWorkoutDay {
                Circle()
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .frame(width: 36, height: 36)
            }
            
            Text("\(calendar.component(.day, from: date))")
                .font(.system(size: 15, weight: isToday ? .bold : .medium))
                .foregroundColor(
                    isWorkoutDay ? .white :
                    isToday ? .accentColor :
                    isCurrentMonth ? .primary : .secondary.opacity(0.5)
                )
        }
        .frame(height: 40)
    }
}

// MARK: - Stat Box
struct StatBox: View {
    let value: String
    let label: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(color)
            
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.regularMaterial)
        )
    }
}

// MARK: - Supporting Types
struct ExerciseProgressItem: Identifiable {
    let id = UUID()
    let exercise: Exercise
    let currentWeight: Double
    let percentGain: Double?
    let isPR: Bool
    let lastLogTimestamp: Date
    let miniChartData: [Double]
}

// MARK: - Helper to extract String from AnyJSON
private func extractString(from json: AnyJSON?) -> String? {
    guard let json = json else { return nil }
    switch json {
    case .string(let value):
        return value
    default:
        return nil
    }
}

// MARK: - Cardio Workout Card
struct CardioWorkoutCard: View {
    let workout: WorkoutSummary
    
    var body: some View {
        HStack(spacing: 14) {
            // Workout type icon
            Image(systemName: workout.icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(Color(hex: workout.activityColor))
                )
            
            // Workout details
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.activityName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.primary)
                
                HStack(spacing: 12) {
                    // Duration
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 11))
                        Text(formatDuration(workout.duration))
                            .font(.system(size: 13))
                    }
                    .foregroundColor(.secondary)
                    
                    // Distance or calories
                    if workout.distanceValue > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.system(size: 11))
                            Text(String(format: "%.1f mi", workout.distanceValue / 1609.34))
                                .font(.system(size: 13))
                        }
                        .foregroundColor(.secondary)
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: "flame")
                                .font(.system(size: 11))
                            Text("\(Int(workout.calories)) cal")
                                .font(.system(size: 13))
                        }
                        .foregroundColor(.secondary)
                    }
                }
            }
            
            Spacer()
            
            // Date
            VStack(alignment: .trailing, spacing: 2) {
                Text(workout.startDate.formatted(date: .abbreviated, time: .omitted))
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                
                Text(workout.startDate.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary.opacity(0.7))
            }
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let hours = Int(duration) / 3600
        let minutes = Int(duration) / 60 % 60
        
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}

// MARK: - Health Metric Row
struct HealthMetricRow: View {
    let label: String
    let value: String
    let unit: String
    let color: Color
    
    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(.primary)
            
            Text(unit)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - Cardio Stat Pill
struct CardioStatPill: View {
    let icon: String
    let value: String
    let label: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(color)
            
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(color.opacity(0.1))
        )
    }
}
