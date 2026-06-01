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
    @State private var chartScrubData: ChartScrubData?
    @State private var showActivityPopup: Bool = false
    @State private var showTrainingLoadPopup: Bool = false
    @State private var trainingLoadDetent: PresentationDetent = .large
    @State private var showStreakCalendar: Bool = false
    @State private var selectedExerciseForSheet: Exercise?
    @State private var dashboardContext: DashboardContext = .strength
    @State private var selectedCardioType: String = "All"
    
    private let activityTypeFilters = ["All", "Run", "Walk", "Cycle", "Swim", "HIIT"]
    
    enum DashboardContext: String, CaseIterable {
        case strength = "Strength"
        case activity = "Activity"
        
        var icon: String {
            switch self {
            case .strength: return "dumbbell.fill"
            case .activity: return "heart.circle.fill"
            }
        }
        
        var color: Color {
            switch self {
            case .strength: return .brandColor
            case .activity: return Color(hex: "32D74B") // Apple green for background tint
            }
        }
        
        var accentColor: Color {
            switch self {
            case .strength: return .brandColor
            case .activity: return Color(hex: "FF2D55") // Apple health red for title/controls
            }
        }
        
        // Compact label for dropdown button
        var shortLabel: String {
            switch self {
            case .strength: return "💪"
            case .activity: return "❤️"
            }
        }
    }
    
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
                    // Header + Chart section
                    VStack(alignment: .leading, spacing: 16) {
                        headerSection
                        
                        // Progress Chart (always visible)
                        chartSection
                    }
                    .padding(.horizontal, 16)
                    .animation(.easeInOut(duration: 0.2), value: chartScrubData != nil)
                    
                    // MARK: - Mega Island (Category Filter + Feed)
                    megaIslandSection
                }
                .padding(.bottom, 100)
            }
            .themeBackground(themeColor)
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
                    .presentationDetents([.medium, .large], selection: $trainingLoadDetent)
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
            .sheet(item: $selectedExerciseForSheet) { exercise in
                NavigationStack {
                    ExerciseSpecificView(exercise: exercise)
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)

        }
    }
    
    // MARK: - Header Section (Large title + Health indicators)
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: dynamic title + separate glass controls
            HStack(alignment: .center, spacing: 10) {
                Text(headerTitle)
                    .font(.brandTitle(size: 34))
                    .foregroundColor(contextAccentColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Spacer(minLength: 8)

                if healthViewModel.isHealthEnabled && healthViewModel.isAuthorized {
                    if healthViewModel.showTrainingLoad && healthViewModel.trainingLoad.currentLoad > 0 {
                        Button {
                            trainingLoadDetent = .large
                            showTrainingLoadPopup = true
                        } label: {
                            TrainingLoadIndicator(data: healthViewModel.trainingLoad)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.capsule)
                    }
                } else {
                    Button {
                        Task {
                            await healthViewModel.requestAuthorization()
                        }
                    } label: {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color(hex: "FF2D55"))
                            .padding(.horizontal, 4)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .tint(Color(hex: "FF2D55"))
                }

                Button {
                    let haptic = UIImpactFeedbackGenerator(style: .medium)
                    haptic.impactOccurred()
                    appViewModel.shouldExpandHistoryCalendar = true
                    selectedTab.wrappedValue = .history
                } label: {
                    StreakBadge(streak: streakInfo.streak, hasLoggedToday: streakInfo.hasLoggedToday)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
            }

            // Bottom row: subtitle metrics + timeframe picker
            HStack(alignment: .center) {
                // Context-aware subtitle
                switch dashboardContext {
                case .strength:
                    if let gain = chartPercentGain {
                        Text(gain.signedPercentage)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                    }
                case .activity:
                    if healthViewModel.isAuthorized {
                        let workouts = filteredActivityWorkouts
                        let rings = healthViewModel.activityRings
                        Text("\(workouts.count) workouts • \(Int(rings.moveCalories)) cal")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                    } else {
                        Text("Connect Apple Health")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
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
        .padding(.top, 10)
    }
    
    // Dynamic header title based on context and category selection
    private var headerTitle: String {
        switch dashboardContext {
        case .strength:
            if let categoryId = selectedCategoryId,
               let category = appViewModel.categories.first(where: { $0.id == categoryId }) {
                return category.name
            }
            return "Progress"
            
        case .activity:
            if selectedCardioType == "All" {
                return "Activity"
            }
            return selectedCardioType
        }
    }
    
    private var contextAccentColor: Color {
        switch dashboardContext {
        case .strength:
            if let categoryId = selectedCategoryId {
                let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
                return Color.categoryColor(for: index)
            }
            return DashboardContext.strength.accentColor
            
        case .activity:
            return DashboardContext.activity.accentColor
        }
    }
    
    // Dynamic theme color based on context and selection
    private var themeColor: Color {
        switch dashboardContext {
        case .strength:
            if let categoryId = selectedCategoryId {
                let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
                return Color.categoryColor(for: index)
            }
            return .brandColor
            
        case .activity:
            return DashboardContext.activity.color
        }
    }
    
    // MARK: - Mega Island Section (Category Filter + Feed unified)
    private var megaIslandSection: some View {
        VStack(spacing: 0) {
            // Header: Show scrub data if active, otherwise show filters
            ZStack {
                if let scrubData = chartScrubData {
                    scrubDataIslandHeader(scrubData)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .top)),
                            removal: .opacity.combined(with: .move(edge: .bottom))
                        ))
                } else {
                    categoryFilterBar
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .bottom)),
                            removal: .opacity.combined(with: .move(edge: .top))
                        ))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 12)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: chartScrubData != nil)
            
            // Subtle separator between filter bar and feed
            Rectangle()
                .fill(Color(UIColor.separator).opacity(0.3))
                .frame(height: 0.5)
                .padding(.horizontal, 16)
            
            // Content feed below (seamlessly connected)
            integratedFeedContent
                .padding(.bottom, 8)
        }
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color(UIColor.separator).opacity(0.24), lineWidth: 0.6)
        )
        .padding(.horizontal, 16)
    }
    
    // MARK: - Scrub Data Island Header
    private func scrubDataIslandHeader(_ scrubData: ChartScrubData) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(scrubData.date, format: .dateTime.month(.wide).day())
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("SCRUBBING PROGRESS")
                    .font(.system(size: 10, weight: .black))
                    .foregroundColor(.secondary.opacity(0.8))
                    .kerning(0.5)
            }
            
            Spacer()
            
            if let gain = scrubData.percentageGain {
                HStack(spacing: 6) {
                    Image(systemName: gain >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 11, weight: .bold))
                    
                    Text(gain.signedPercentage)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                }
                .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill((gain >= 0 ? Color.positiveGain : Color.negativeGain).opacity(0.12))
                )
            }
        }
        .frame(height: 38)
    }
    
    
    // MARK: - Category Filter Bar (for mega island)
    private var categoryFilterBar: some View {
        HStack(spacing: 10) {
            // Dynamic activity toggle (ring when connected)
            Button {
                let switchingToActivity = dashboardContext != .activity
                
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    dashboardContext = switchingToActivity ? .activity : .strength
                    chartScrubData = nil
                    
                    if switchingToActivity {
                        selectedCategoryId = nil
                    } else {
                        selectedCardioType = "All"
                    }
                }
            } label: {
                let isActivitySelected = dashboardContext == .activity
                let activityAccent = Color(hex: "FF2D55")
                
                ZStack {
                    if isActivitySelected {
                        Circle()
                            .fill(activityAccent.opacity(0.12))
                    }
                    
                    if healthViewModel.isHealthEnabled && healthViewModel.isAuthorized {
                        ActivityRingsView(
                            data: healthViewModel.activityRings,
                            size: 28,
                            lineWidth: 3,
                            showLabels: false
                        )
                    } else {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(isActivitySelected ? activityAccent : .secondary)
                    }
                }
                .frame(width: 38, height: 38)
                .glassEffect()
                .overlay(
                    Circle()
                        .stroke(isActivitySelected ? activityAccent.opacity(0.8) : Color.clear, lineWidth: 1.5)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Activity mode")
            .accessibilityValue(dashboardContext == .activity ? "Selected" : "Not selected")
            .accessibilityHint("Tap to toggle between strength and activity")
            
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
            } else {
                // Activity: Workout type pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(activityTypeFilters, id: \.self) { type in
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
                                            .fill(selectedCardioType == type ? contextAccentColor : Color(UIColor.tertiarySystemFill))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            
            Spacer(minLength: 8)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: dashboardContext)
    }
    
    // MARK: - Integrated Feed Content (for mega island)
    private var integratedFeedContent: some View {
        VStack(spacing: 0) {
            switch dashboardContext {
            case .strength:
                strengthFeedContent
            case .activity:
                activityFeedContent
            }
        }
    }
    
    // MARK: - Strength Feed Content
    private var strengthFeedContent: some View {
        VStack(spacing: 0) {
            if let scrubData = chartScrubData {
                // When scrubbing, show the specific values for that date
                scrubbedFeedContent(scrubData)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if exerciseProgressItems.isEmpty {
                EmptyStateView(
                    icon: "dumbbell.fill",
                    title: "No Progress Data Yet",
                    message: "Start logging your workouts to see progress!"
                )
                .padding(.vertical, 40)
            } else {
                let feedItems = buildIntegratedFeed()
                
                ForEach(feedItems) { item in
                    switch item {
                    case .exercise(let exerciseItem):
                        let categoryIndex = appViewModel.categories.firstIndex { $0.id == exerciseItem.exercise.categoryId } ?? 0
                        let color = Color.categoryColor(for: categoryIndex)

                        Button {
                            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                            impactFeedback.impactOccurred()
                            selectedExerciseForSheet = exerciseItem.exercise
                        } label: {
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
                        Button {
                            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                            impactFeedback.impactOccurred()
                            showActivityPopup = true
                        } label: {
                            HealthMetricCardIsland(type: type, value: value, subtitle: subtitle)
                        }
                        .buttonStyle(.plain)
                        
                    case .workout(let workout):
                        Button {
                            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                            impactFeedback.impactOccurred()
                            showActivityPopup = true // Workouts also open activity detail for now
                        } label: {
                            WorkoutRowIsland(workout: workout)
                        }
                        .buttonStyle(.plain)
                        
                    }
                }
            }
        }
    }
    
    // MARK: - Scrubbed Feed Content
    private func scrubbedFeedContent(_ scrubData: ChartScrubData) -> some View {
        let isOverallView = selectedCategoryId == nil
        
        // Determine which values to show
        let activeValues: [(key: String, value: Double)] = {
            if isOverallView {
                return scrubData.values.sorted(by: { $0.key < $1.key })
            } else {
                if let activeSeries = scrubData.activeSeriesOnDate {
                    return scrubData.values
                        .filter { activeSeries.contains($0.key) }
                        .sorted(by: { $0.key < $1.key })
                } else {
                    return scrubData.values.filter { $0.value > 0 }.sorted(by: { $0.key < $1.key })
                }
            }
        }()
        
        return VStack(spacing: 0) {
            ForEach(activeValues, id: \.key) { series, value in
                let color = colorForSeries(series)
                
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(series)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(color)
                        
                        Text(isOverallView ? "Category Gain" : "Recorded Weight")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary.opacity(0.8))
                    }
                    
                    Spacer()
                    
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(value.formatted())
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        
                        Text(isOverallView ? "%" : "lbs")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                
                Divider()
                    .padding(.leading, 16)
            }
        }
    }
    
    
    // MARK: - Activity Feed Content
    private var activityFeedContent: some View {
        VStack(spacing: 0) {
            if !healthViewModel.isAuthorized {
                VStack(spacing: 12) {
                    EmptyStateView(
                        icon: "heart.fill",
                        title: "Connect Apple Health",
                        message: "View activity rings, workouts, and daily metrics"
                    )
                    
                    Button {
                        Task {
                            await healthViewModel.requestAuthorization()
                        }
                    } label: {
                        Text("Connect Apple Health")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(
                                Capsule()
                                    .fill(contextAccentColor)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 40)
            } else {
                let todayMetrics = healthViewModel.todayMetrics
                
                // Premium Metrics Grid inside Feed
                let columns = [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ]
                
                LazyVGrid(columns: columns, spacing: 12) {
                    if todayMetrics.steps > 0 {
                        Button { showActivityPopup = true } label: {
                            DashboardMetricCard(type: .steps, value: todayMetrics.steps)
                        }
                        .buttonStyle(ScaleButtonStyle())
                    }
                    
                    if todayMetrics.distance > 0 {
                        Button { showActivityPopup = true } label: {
                            DashboardMetricCard(type: .distance, value: todayMetrics.distance)
                        }
                        .buttonStyle(ScaleButtonStyle())
                    }
                    
                    if todayMetrics.heartRate > 0 {
                        let subtitle = todayMetrics.restingHeartRate > 0 ?
                            "Resting: \(Int(todayMetrics.restingHeartRate))" : nil
                        
                        Button { showActivityPopup = true } label: {
                            DashboardMetricCard(type: .heartRate, value: todayMetrics.heartRate, subtitle: subtitle)
                        }
                        .buttonStyle(ScaleButtonStyle())
                    }
                    
                    if todayMetrics.sleepHours > 0 {
                        Button { showActivityPopup = true } label: {
                            DashboardMetricCard(type: .sleep, value: todayMetrics.sleepHours)
                        }
                        .buttonStyle(ScaleButtonStyle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                
                Divider()
                    .padding(.horizontal, 16)
                
                if filteredActivityWorkouts.isEmpty {
                    EmptyStateView(
                        icon: "figure.run",
                        title: selectedCardioType == "All" ? "No Activity Workouts" : "No \(selectedCardioType) Workouts",
                        message: selectedCardioType == "All" ?
                            "Start a workout and sync Apple Health to see it here" :
                            "Try a different filter to view more workouts"
                    )
                    .padding(.vertical, 30)
                } else {
                    HStack {
                        Text(selectedCardioType == "All" ? "Recent Workouts" : "\(selectedCardioType) Workouts")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(contextAccentColor)
                        
                        Spacer()
                        
                        Text("\(filteredActivityWorkouts.count)")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 6)
                    
                    ForEach(filteredActivityWorkouts) { workout in
                        Button { showActivityPopup = true } label: {
                            DashboardWorkoutRow(workout: workout)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
    
    private var filteredActivityWorkouts: [WorkoutSummary] {
        guard selectedCardioType != "All" else { return healthViewModel.recentWorkouts }
        return healthViewModel.recentWorkouts.filter(workoutMatchesSelectedType)
    }
    
    private func workoutMatchesSelectedType(_ workout: WorkoutSummary) -> Bool {
        switch selectedCardioType {
        case "Run":
            return workout.activityName == "Run"
        case "Walk":
            return workout.activityName == "Walk"
        case "Cycle":
            return workout.activityName == "Cycle"
        case "Swim":
            return workout.activityName == "Swim"
        case "HIIT":
            return workout.activityName == "HIIT"
        default:
            return true
        }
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
                // Strength: Show progress chart only (Training Load accessible via badge)
                progressChartContent
                
            case .activity:
                // Activity: Rings + weekly summary
                activityOverviewChart
            }
        }
    }
    
    // MARK: - Activity Overview
    private var activityOverviewChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            if healthViewModel.isAuthorized {
                let rings = healthViewModel.activityRings
                let workouts = filteredActivityWorkouts
                let totalDuration = workouts.reduce(0) { $0 + $1.duration }
                let totalCalories = workouts.reduce(0) { $0 + $1.calories }
                
                Button {
                    let haptic = UIImpactFeedbackGenerator(style: .medium)
                    haptic.impactOccurred()
                    showActivityPopup = true
                } label: {
                    VStack(alignment: .center, spacing: 20) {
                        // Hero Rings centered
                        if healthViewModel.showActivityRings {
                            ActivityRingsView(
                                data: rings,
                                size: 160,
                                lineWidth: 18,
                                showLabels: true
                            )
                            .shadow(color: .black.opacity(0.15), radius: 10, x: 0, y: 5)
                            .padding(.top, 8)
                        }
                        
                        // Ring breakdown pills
                        HStack(spacing: 0) {
                            ringStatPill(icon: "flame.fill", color: Color(hex: "FF2D55"), value: "\(Int(rings.moveCalories))", unit: "CAL")
                            Spacer()
                            ringStatPill(icon: "figure.run", color: Color(hex: "34C759"), value: "\(Int(rings.exerciseMinutes))", unit: "MIN")
                            Spacer()
                            ringStatPill(icon: "figure.stand", color: Color(hex: "00C7BE"), value: "\(Int(rings.standHours))", unit: "HRS")
                        }
                        .padding(.horizontal, 10)
                        
                        Divider()
                            .background(Color(UIColor.separator).opacity(0.5))
                            .padding(.horizontal, 10)
                        
                        // Workout summary stats
                        HStack(spacing: 0) {
                            workoutStatItem(value: "\(workouts.count)", label: "WORKOUTS", color: contextAccentColor)
                            Spacer()
                            workoutStatItem(value: formatMinutes(totalDuration / 60), label: "TOTAL TIME", color: contextAccentColor)
                            Spacer()
                            workoutStatItem(value: "\(Int(totalCalories))", label: "ACTIVE CAL", color: contextAccentColor)
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 8)
                    }
                    .padding(20)
                    .background(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(.ultraThinMaterial)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(contextAccentColor.opacity(0.2), lineWidth: 1)
                    )
                }
                .buttonStyle(ScaleButtonStyle(scale: 0.98))
                .padding(.vertical, 8)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundColor(contextAccentColor)
                    
                    Text("Connect Apple Health")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    Text("Enable Apple Health to see activity rings and cardio summary")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    
                    Button {
                        Task {
                            await healthViewModel.requestAuthorization()
                        }
                    } label: {
                        Text("Connect")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(
                                Capsule()
                                    .fill(contextAccentColor)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(contextAccentColor.opacity(0.15), lineWidth: 1)
                )
            }
        }
    }
    
    private func formatMinutes(_ minutes: TimeInterval) -> String {
        let mins = Int(minutes)
        if mins >= 60 {
            return "\(mins / 60)h \(mins % 60)m"
        }
        return "\(mins)m"
    }
    
    private func ringStatPill(icon: String, color: Color, value: String, unit: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(color)
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            Text(unit)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.secondary)
        }
    }

    private func workoutStatItem(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.secondary)
        }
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
                VStack(spacing: 12) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(.secondary)

                    Text("No Data Yet")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.primary)

                    Text("Start logging workouts to see your progress chart!")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(themeColor.opacity(0.15), lineWidth: 1)
                )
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
                            .foregroundStyle(themeColor.gradient)
                            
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
                                .fill(themeColor)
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
    
    var id: String {
        switch self {
        case .exercise(let item): return "exercise-\(item.id)"
        case .healthMetric(let type, _, _): return "health-\(type.rawValue)"
        case .workout(let workout): return "workout-\(workout.id)"
        }
    }
}

// MARK: - Training Load Indicator (Compact for header)
struct TrainingLoadIndicator: View {
    let data: TrainingLoadData
    
    var body: some View {
        HStack(spacing: 5) {
            // Trend icon above progress bar
            VStack(spacing: 3) {
                Image(systemName: data.trend.icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(hex: data.loadLevel.color))
                
                // Mini progress bar
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(UIColor.tertiarySystemFill))
                        .frame(width: 28, height: 5)
                    
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(hex: data.loadLevel.color))
                        .frame(width: 28 * min(data.currentLoad / 100, 1.0), height: 5)
                }
            }
            
            Text("\(Int(data.currentLoad))")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(Color(hex: data.loadLevel.color))
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Activity Detail Sheet
struct ActivityDetailSheet: View {
    @ObservedObject var healthViewModel: HealthViewModel
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Background
                Color.black.edgesIgnoringSafeArea(.all)
                
                // Ambient Glowing Orbs
                GeometryReader { geo in
                    Circle()
                        .fill(Color(hex: "FF2D55").opacity(0.25))
                        .frame(width: geo.size.width * 0.8, height: geo.size.width * 0.8)
                        .blur(radius: 60)
                        .offset(x: -geo.size.width * 0.2, y: -geo.size.height * 0.1)
                    
                    Circle()
                        .fill(Color(hex: "34C759").opacity(0.25))
                        .frame(width: geo.size.width * 0.7, height: geo.size.width * 0.7)
                        .blur(radius: 60)
                        .offset(x: geo.size.width * 0.3, y: geo.size.height * 0.2)
                    
                    Circle()
                        .fill(Color(hex: "00C7BE").opacity(0.25))
                        .frame(width: geo.size.width * 0.6, height: geo.size.width * 0.6)
                        .blur(radius: 60)
                        .offset(x: -geo.size.width * 0.1, y: geo.size.height * 0.4)
                }
                .ignoresSafeArea()
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 32) {
                        // Hero Rings Section
                        VStack(spacing: 30) {
                            ActivityRingsView(
                                data: healthViewModel.activityRings,
                                size: 180,
                                lineWidth: 22,
                                showLabels: true
                            )
                            .shadow(color: .black.opacity(0.4), radius: 20, x: 0, y: 10)
                            
                            // Compact ring stats
                            HStack(spacing: 20) {
                                ringStatHero(icon: "flame.fill", color: Color(hex: "FF2D55"), value: "\(Int(healthViewModel.activityRings.moveCalories))", goal: "\(Int(healthViewModel.activityRings.moveGoal))", label: "MOVE")
                                
                                Divider()
                                    .background(Color.white.opacity(0.2))
                                    .frame(height: 40)
                                
                                ringStatHero(icon: "figure.run", color: Color(hex: "34C759"), value: "\(Int(healthViewModel.activityRings.exerciseMinutes))", goal: "\(Int(healthViewModel.activityRings.exerciseGoal))", label: "EXERCISE")
                                
                                Divider()
                                    .background(Color.white.opacity(0.2))
                                    .frame(height: 40)
                                
                                ringStatHero(icon: "figure.stand", color: Color(hex: "00C7BE"), value: "\(Int(healthViewModel.activityRings.standHours))", goal: "\(Int(healthViewModel.activityRings.standGoal))", label: "STAND")
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 18)
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 24, style: .continuous)
                                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
                            )
                        }
                        .padding(.top, 24)
                        
                        // Premium Health Metrics Grid
                        let columns = [
                            GridItem(.flexible(), spacing: 16),
                            GridItem(.flexible(), spacing: 16)
                        ]
                        
                        LazyVGrid(columns: columns, spacing: 16) {
                            if healthViewModel.todayMetrics.steps > 0 {
                                PremiumMetricCard(type: .steps, value: healthViewModel.todayMetrics.steps)
                            }
                            
                            if healthViewModel.todayMetrics.heartRate > 0 {
                                PremiumMetricCard(
                                    type: .heartRate,
                                    value: healthViewModel.todayMetrics.heartRate,
                                    subtitle: healthViewModel.todayMetrics.restingHeartRate > 0 ?
                                        "Resting: \(Int(healthViewModel.todayMetrics.restingHeartRate))" : nil
                                )
                            }
                            
                            if healthViewModel.todayMetrics.sleepHours > 0 {
                                PremiumMetricCard(type: .sleep, value: healthViewModel.todayMetrics.sleepHours)
                            }
                            
                            if healthViewModel.todayMetrics.distance > 0 {
                                PremiumMetricCard(type: .distance, value: healthViewModel.todayMetrics.distance)
                            }
                        }
                        
                        // Today's Workouts
                        if !healthViewModel.todayWorkouts.isEmpty {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("TODAY'S WORKOUTS")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.6))
                                    .kerning(1.2)
                                    .padding(.leading, 8)
                                
                                VStack(spacing: 12) {
                                    ForEach(healthViewModel.todayWorkouts) { workout in
                                        PremiumWorkoutRow(workout: workout)
                                    }
                                }
                            }
                            .padding(.top, 8)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 60)
                }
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
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }
    
    private func ringStatHero(icon: String, color: Color, value: String, goal: String, label: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(color)
            
            VStack(spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("/\(goal)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.5))
                }
                
                Text(label)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Premium Metric Card
struct PremiumMetricCard: View {
    let type: HealthMetricType
    let value: Double
    var subtitle: String? = nil
    
    var formattedValue: String {
        switch type {
        case .activeCalories, .steps:
            return value >= 1000 ? String(format: "%.1fk", value / 1000) : "\(Int(value))"
        case .exerciseTime:
            return "\(Int(value))"
        case .heartRate:
            return "\(Int(value))"
        case .sleep:
            let hours = Int(value)
            let minutes = Int((value - Double(hours)) * 60)
            return "\(hours)h \(minutes)m"
        case .distance:
            return String(format: "%.1f", value)
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: type.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: type.color))
                
                Spacer()
                
                Text(type.rawValue.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(formattedValue)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    
                    if type != .sleep {
                        Text(type.unit)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.6))
                    }
                }
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color(hex: type.color).opacity(0.9))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(hex: type.color).opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Premium Workout Row
struct PremiumWorkoutRow: View {
    let workout: WorkoutSummary
    
    var body: some View {
        HStack(spacing: 16) {
            // Icon
            ZStack {
                Circle()
                    .fill(Color(hex: "32D74B").opacity(0.2))
                    .frame(width: 52, height: 52)
                
                Image(systemName: workout.activityIcon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(Color(hex: "32D74B"))
            }
            
            // Info
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.activityName)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                
                Text(workout.startDate, format: .dateTime.hour().minute())
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
            }
            
            Spacer()
            
            // Stats
            VStack(alignment: .trailing, spacing: 4) {
                Text(workout.durationFormatted)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                
                Text("\(Int(workout.calories)) kcal")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Color(hex: "FF2D55").opacity(0.9))
            }
        }
        .padding(16)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.15), lineWidth: 1)
        )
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
                    // 1. Main Training Load Card
                    TrainingLoadCard(data: data)
                    
                    // 2. Training Load History Chart (Moved up for immediate visual impact)
                    if !data.dailyLoadHistory.isEmpty {
                        TrainingLoadHistoryChart(history: data.dailyLoadHistory)
                    }
                    
                    // 3. Source Breakdown Rings
                    if data.strengthLoadContribution > 0 || data.weeklyWorkouts > 0 {
                        loadSourcesCard
                    }
                    
                    // 4. The Science (ACWR) Card
                    acwrScienceCard
                    
                    // 5. Data & Factors Card
                    dataFactorsCard
                    
                    // 6. Load Levels Guide Card
                    loadLevelsCard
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
    
    // MARK: - Sub-Cards
    
    private var loadSourcesCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Load Sources")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.primary)
            
            HStack(spacing: 16) {
                // Strength contribution
                VStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .stroke(Color.brandColor.opacity(0.2), lineWidth: 8)
                            .frame(width: 80, height: 80)
                        
                        Circle()
                            .trim(from: 0, to: data.strengthLoadContribution / 100)
                            .stroke(LinearGradient.brandGradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .frame(width: 80, height: 80)
                            .rotationEffect(.degrees(-90))
                        
                        VStack(spacing: 0) {
                            Image(systemName: "dumbbell.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color.brandColor)
                            Text("\(Int(data.strengthLoadContribution))%")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                        }
                    }
                    
                    Text("Strength")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Cardio contribution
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
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
        )
    }
    
    private var acwrScienceCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .foregroundColor(.accentColor)
                Text("The Science (ACWR)")
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundColor(.primary)
            
            Text("Training load uses the Acute-to-Chronic Workload Ratio, the gold standard in sports science, to prevent overtraining.")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            
            VStack(spacing: 12) {
                insightRow(
                    icon: "bolt.fill", 
                    title: "Current Load", 
                    subtitle: "Total strain from the last 7 days", 
                    value: String(format: "%.1f", data.sevenDayLoad),
                    color: "32D74B"
                )
                insightRow(
                    icon: "calendar.circle.fill", 
                    title: "Baseline", 
                    subtitle: "Average weekly load over the last 28 days", 
                    value: String(format: "%.1f", data.twentyEightDayLoad),
                    color: "32D74B"
                )
                
                // Calculate exact ratio to show the math
                let ratio = data.sevenDayLoad / max(data.twentyEightDayLoad, 1.0)
                insightRow(
                    icon: "arrow.left.and.right", 
                    title: "Trend Ratio", 
                    subtitle: "Compares Current Load against Baseline", 
                    value: String(format: "%.2fx", ratio),
                    color: "32D74B"
                )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
        )
    }
    
    private var dataFactorsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "link")
                    .foregroundColor(.accentColor)
                Text("Data Integration")
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundColor(.primary)
            
            Text("Your load is seamlessly calculated by merging two precise data sources:")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            
            HStack(spacing: 12) {
                // GrindSheet
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "dumbbell.fill")
                        .font(.system(size: 20))
                        .foregroundColor(Color(hex: "FF6B35"))
                    Text("GrindSheet")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    Text("Tracks exact weight volume, frequency, and exercise variety.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(UIColor.tertiarySystemFill))
                .cornerRadius(12)
                
                // Apple Watch
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "applewatch")
                        .font(.system(size: 20))
                        .foregroundColor(Color(hex: "32D74B"))
                    Text("Apple Watch")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    Text("Tracks cardio duration, calories burned, and heart rate.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(UIColor.tertiarySystemFill))
                .cornerRadius(12)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
        )
    }
    
    private var loadLevelsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Load Levels Guide")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.primary)
            
            VStack(spacing: 12) {
                loadLevelRow(level: "Very Low", range: "0-20", color: "64748B", description: "Light activity, good for recovery")
                loadLevelRow(level: "Low", range: "20-40", color: "6366F1", description: "Moderate activity level")
                loadLevelRow(level: "Moderate", range: "40-70", color: "A855F7", description: "Balanced training")
                loadLevelRow(level: "High", range: "70-100", color: "F97316", description: "Intense training period")
                loadLevelRow(level: "Very High", range: "100+", color: "DC2626", description: "Consider extra recovery")
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
        )
    }
    
    // MARK: - Helpers
    
    private func insightRow(icon: String, title: String, subtitle: String, value: String? = nil, color: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: color).opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color(hex: color))
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            Spacer()
            
            if let value = value {
                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
            }
        }
    }
    
    private func loadLevelRow(level: String, range: String, color: String, description: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: color))
                .frame(width: 4, height: 32)
            
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(level)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(range)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                }
                Text(description)
                    .font(.system(size: 13))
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
                        .foregroundStyle(LinearGradient.brandGradient)
                        .cornerRadius(3)
                        
                        // Cardio bars stacked on top
                        BarMark(
                            x: .value("Date", day.date, unit: .day),
                            y: .value("Load", day.cardioLoad)
                        )
                        .foregroundStyle(Color(hex: "32D74B").gradient)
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
                                    .fill(Color(hex: "32D74B"))
                                    .frame(height: max(CGFloat(day.cardioLoad / maxLoad) * 100, 0))
                                
                                // Strength (bottom)
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(LinearGradient.brandGradient)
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
                        .fill(LinearGradient.brandGradient)
                        .frame(width: 12, height: 12)
                    Text("Strength")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(hex: "32D74B"))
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
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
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
                .font(.brandTitle(size: 56))
                .foregroundColor(streak > 0 && hasLoggedToday ? .primary : .secondary)
            
            Text(streak == 1 ? "Day Streak" : "Day Streak")
                .font(.brandHeading(size: 17))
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
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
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
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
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
        VStack(spacing: 0) {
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
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
            
            Divider()
                .padding(.leading, 16)
        }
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

// MARK: - Dashboard Metric Card
struct DashboardMetricCard: View {
    let type: HealthMetricType
    let value: Double
    var subtitle: String? = nil
    
    var formattedValue: String {
        switch type {
        case .activeCalories, .steps:
            return value >= 1000 ? String(format: "%.1fk", value / 1000) : "\(Int(value))"
        case .exerciseTime:
            return "\(Int(value))"
        case .heartRate:
            return "\(Int(value))"
        case .sleep:
            let hours = Int(value)
            let minutes = Int((value - Double(hours)) * 60)
            return "\(hours)h \(minutes)m"
        case .distance:
            return String(format: "%.1f", value)
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: type.icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color(hex: type.color))
                
                Spacer()
                
                Text(type.rawValue.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.secondary)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(formattedValue)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    
                    if type != .sleep {
                        Text(type.unit)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                }
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
        )
    }
}

// MARK: - Dashboard Workout Row
struct DashboardWorkoutRow: View {
    let workout: WorkoutSummary
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                // Icon
                ZStack {
                    Circle()
                        .fill(Color(hex: "32D74B").opacity(0.15))
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: workout.activityIcon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color(hex: "32D74B"))
                }
                
                // Info
                VStack(alignment: .leading, spacing: 3) {
                    Text(workout.activityName)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.primary)
                    
                    Text(workout.startDate, format: .dateTime.month().day().hour().minute())
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Stats
                VStack(alignment: .trailing, spacing: 3) {
                    Text(workout.durationFormatted)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    
                    Text("\(Int(workout.calories)) kcal")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color(hex: "FF2D55"))
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
            
            Divider()
                .padding(.leading, 16)
        }
    }
}
