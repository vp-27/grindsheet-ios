import SwiftUI
import Supabase
import Charts

struct HomeView: View {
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
    @State private var searchQuery: String = ""
    @State private var isSearching = false
    @State private var chartData: [ProgressChartDataPoint] = []
    @State private var chartPercentGain: Double?
    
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
            case .activity: return Color.activityGreen // Apple green for background tint
            }
        }
        
        var accentColor: Color {
            switch self {
            case .strength: return .brandColor
            case .activity: return Color.ringMove // Apple health red for title/controls
            }
        }
        
    }
    
    // Streak across strength logs AND HealthKit workouts (Apple Watch, etc.)
    private var streakInfo: (streak: Int, hasLoggedToday: Bool) {
        appViewModel.streakInfo(healthDates: healthViewModel.workoutDatesForStreak)
    }
    
    /// Exercise rows for the feed, honouring the selected category.
    private var exerciseProgressItems: [ExerciseProgressItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // While searching, look across every category (the category chips are about browsing)
        if isSearching && !query.isEmpty {
            return appViewModel.progressItems.filter { item in
                item.exercise.name.localizedCaseInsensitiveContains(query)
                    || appViewModel.getCategoryName(id: item.exercise.categoryId).localizedCaseInsensitiveContains(query)
            }
        }
        
        guard let categoryId = selectedCategoryId else { return appViewModel.progressItems }
        return appViewModel.progressItems.filter { $0.exercise.categoryId == categoryId }
    }
    
    /// Recomputes the chart series and headline gain. Runs only when the inputs change
    /// (timeframe, category or underlying data), not on every render or scrub tick.
    private func refreshChart() {
        guard let categoryId = selectedCategoryId else {
            // Overall progress: average the percentage gains across categories
            let data = appViewModel.getOverallProgressChartData(timeframe: timeframe)
            chartData = data
            if let values = data.last?.categoryValues?.values, !values.isEmpty {
                chartPercentGain = values.reduce(0, +) / Double(values.count)
            } else {
                chartPercentGain = nil
            }
            return
        }
        
        // Category-specific: average percentage gain from the first to the last point
        let data = appViewModel.getCategoryProgressChartData(categoryId: categoryId, timeframe: timeframe)
        chartData = data
        
        guard data.count >= 2,
              let firstPoint = data.first?.categoryValues,
              let lastPoint = data.last?.categoryValues else {
            chartPercentGain = nil
            return
        }
        
        var totalGain = 0.0
        var validExercises = 0
        for (exerciseName, endWeight) in lastPoint {
            if let startWeight = firstPoint[exerciseName], startWeight > 0 {
                totalGain += ((endWeight - startWeight) / startWeight) * 100
                validExercises += 1
            }
        }
        chartPercentGain = validExercises > 0 ? totalGain / Double(validExercises) : nil
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    // Header + Chart section
                    VStack(alignment: .leading, spacing: 16) {
                        headerSection
                        
                        if isSearching && dashboardContext == .strength {
                            InlineSearchField(text: $searchQuery, prompt: "Search exercises") {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                                    isSearching = false
                                    searchQuery = ""
                                }
                            }
                            .padding(.horizontal, 4)
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }
                        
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
                refreshChart()
                // Fetch health data when view appears
                if healthViewModel.isHealthEnabled && healthViewModel.isAuthorized {
                    await healthViewModel.fetchAllHealthData()
                }
                // Ensure exercise logs are synced for training load
                healthViewModel.updateExerciseLogs(appViewModel.exerciseLogs)
            }
            .onChange(of: appViewModel.dataRevision) { _, _ in
                // Any change to logs/exercises/categories (including edits that keep the
                // same count) refreshes the chart and the training load.
                refreshChart()
                healthViewModel.updateExerciseLogs(appViewModel.exerciseLogs)
            }
            .onChange(of: timeframe) { _, _ in refreshChart() }
            .onChange(of: selectedCategoryId) { _, _ in refreshChart() }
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
                    workoutDates: appViewModel.workoutDays(including: healthViewModel.workoutDatesForStreak)
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedExerciseForSheet) { exercise in
                NavigationStack {
                    ExerciseDetailView(exercise: exercise)
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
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
                            .foregroundColor(Color.ringMove)
                            .padding(.horizontal, 4)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .tint(Color.ringMove)
                }

                if dashboardContext == .strength {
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
                    .accessibilityLabel(isSearching ? "Close search" : "Search exercises")
                }

                Button {
                    Haptics.primary()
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
                            .scaledFont(size: 22, weight: .bold, design: .rounded)
                            .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                    }
                case .activity:
                    if healthViewModel.isAuthorized {
                        let workouts = filteredActivityWorkouts
                        let rings = healthViewModel.activityRings
                        Text("\(workouts.count) workout\(workouts.count == 1 ? "" : "s") • \(Int(rings.moveCalories)) cal")
                            .scaledFont(size: 16, weight: .medium)
                            .foregroundColor(.secondary)
                    } else {
                        Text("Connect Apple Health")
                            .scaledFont(size: 16, weight: .medium)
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
        .padding(.horizontal, 4)   // + 16 from the parent stack = the shared 20pt page gutter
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
                return appViewModel.categoryColor(forCategoryId: categoryId)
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
                return appViewModel.categoryColor(forCategoryId: categoryId)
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
        .appCard(cornerRadius: 24)
        .padding(.horizontal, 16)
    }
    
    // MARK: - Scrub Data Island Header
    private func scrubDataIslandHeader(_ scrubData: ChartScrubData) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(scrubData.date, format: .dateTime.month(.wide).day())
                    .scaledFont(size: 17, weight: .bold)
                    .foregroundColor(.primary)
                
                Text("SCRUBBING PROGRESS")
                    .scaledFont(size: 10, weight: .black)
                    .foregroundColor(.secondary.opacity(0.8))
                    .kerning(0.5)
            }
            
            Spacer()
            
            if let gain = scrubData.percentageGain {
                HStack(spacing: 6) {
                    Image(systemName: gain >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 11, weight: .bold))
                    
                    Text(gain.signedPercentage)
                        .scaledFont(size: 17, weight: .bold, design: .rounded)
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
                let activityAccent = Color.ringMove
                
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
                let categoryItems: [ScrollableSegmentPicker<UUID>.SegmentItem] = appViewModel.categories.map { category in
                    ScrollableSegmentPicker<UUID>.SegmentItem(
                        id: category.id,
                        title: category.name,
                        color: appViewModel.categoryColor(forCategoryId: category.id)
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
                                    .scaledFont(size: 13, weight: .medium)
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
        LazyVStack(spacing: 0) {
            if let scrubData = chartScrubData {
                // When scrubbing, show the specific values for that date
                scrubbedFeedContent(scrubData)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if exerciseProgressItems.isEmpty {
                Group {
                    if isSearching && !searchQuery.isEmpty {
                        EmptyStateView(
                            icon: "magnifyingglass",
                            title: "No Matches",
                            message: "No logged exercises match \"\(searchQuery)\""
                        )
                    } else {
                        EmptyStateView(
                            icon: "dumbbell.fill",
                            title: "No Progress Data Yet",
                            message: "Start logging your workouts to see progress!"
                        )
                    }
                }
                .padding(.vertical, 40)
            } else {
                let feedItems = buildIntegratedFeed()
                
                ForEach(feedItems) { item in
                    switch item {
                    case .exercise(let exerciseItem):
                        let color = appViewModel.categoryColor(forCategoryId: exerciseItem.exercise.categoryId)

                        Button {
                            Haptics.tap()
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
                            Haptics.tap()
                            showActivityPopup = true
                        } label: {
                            HealthMetricCardIsland(type: type, value: value, subtitle: subtitle)
                        }
                        .buttonStyle(.plain)
                        
                    case .workout(let workout):
                        Button {
                            Haptics.tap()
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
                            .scaledFont(size: 15, weight: .semibold)
                            .foregroundColor(color)
                        
                        Text(isOverallView ? "Category Gain" : "Recorded Weight")
                            .scaledFont(size: 11, weight: .medium)
                            .foregroundColor(.secondary.opacity(0.8))
                    }
                    
                    Spacer()
                    
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(isOverallView ? value.formatted() : WeightUnit.formatValue(value))
                            .scaledFont(size: 20, weight: .bold, design: .rounded)
                            .foregroundColor(.primary)
                        
                        Text(isOverallView ? "%" : appViewModel.weightUnit.symbol)
                            .scaledFont(size: 13, weight: .medium)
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
                            .scaledFont(size: 14, weight: .semibold)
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
                            .scaledFont(size: 15, weight: .bold, design: .rounded)
                            .foregroundColor(contextAccentColor)
                        
                        Spacer()
                        
                        Text("\(filteredActivityWorkouts.count)")
                            .scaledFont(size: 13, weight: .bold)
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
    
    // Helper to get color for a series name
    private func colorForSeries(_ series: String) -> Color {
        if selectedCategoryId == nil {
            // Overall progress: series are category names
            return Color.categoryColor(named: series)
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
                    Haptics.primary()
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
                            ringStatPill(icon: "flame.fill", color: Color.ringMove, value: "\(Int(rings.moveCalories))", unit: "CAL")
                            Spacer()
                            ringStatPill(icon: "figure.run", color: Color.activityGreen, value: "\(Int(rings.exerciseMinutes))", unit: "MIN")
                            Spacer()
                            ringStatPill(icon: "figure.stand", color: Color.ringStand, value: "\(Int(rings.standHours))", unit: "HRS")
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
                    .appCard(cornerRadius: Radius.xl, tint: contextAccentColor)
                }
                .buttonStyle(ScaleButtonStyle(scale: 0.98))
                .padding(.vertical, 8)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundColor(contextAccentColor)
                    
                    Text("Connect Apple Health")
                        .scaledFont(size: 18, weight: .semibold)
                        .foregroundColor(.primary)
                    
                    Text("Enable Apple Health to see activity rings and cardio summary")
                        .scaledFont(size: 14)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    
                    Button {
                        Task {
                            await healthViewModel.requestAuthorization()
                        }
                    } label: {
                        Text("Connect")
                            .scaledFont(size: 14, weight: .semibold)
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
                .appCard(cornerRadius: Radius.lg, tint: contextAccentColor)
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
                .scaledFont(size: 18, weight: .bold, design: .rounded)
                .foregroundColor(.primary)
            Text(unit)
                .scaledFont(size: 10, weight: .bold, design: .rounded)
                .foregroundColor(.secondary)
        }
    }

    private func workoutStatItem(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .scaledFont(size: 16, weight: .bold, design: .rounded)
                .foregroundColor(color)
            Text(label)
                .scaledFont(size: 10, weight: .bold, design: .rounded)
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - Progress Chart Content
    private var progressChartContent: some View {
        Group {
            // Colors: for overall progress, use category colors; for category-specific, use exercise colors
            let chartColors: [String: Color] = {
                if selectedCategoryId == nil {
                    // Overall progress: one line per category
                    return appViewModel.categoryColorsByName
                } else {
                    // Category-specific: one line per exercise in the category
                    let categoryExercises = appViewModel.exercises.filter { $0.categoryId == selectedCategoryId }
                    return Dictionary(
                        categoryExercises.enumerated().map { ($0.element.name, Color.exerciseColor(for: $0.offset)) },
                        uniquingKeysWith: { first, _ in first }
                    )
                }
            }()
            
            if chartData.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(.secondary)

                    Text("No Data Yet")
                        .scaledFont(size: 18, weight: .semibold)
                        .foregroundColor(.primary)

                    Text("Start logging workouts to see your progress chart!")
                        .scaledFont(size: 14)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
                .padding(.vertical, 16)
                .appCard(cornerRadius: Radius.lg, tint: themeColor)
            } else {
                ProgressChart(
                    data: chartData,
                    yAxisLabel: selectedCategoryId == nil ? "Gain %" : "Weight (\(appViewModel.weightUnit.symbol))",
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
                .scaledFont(size: 15, weight: .bold, design: .rounded)
                .foregroundColor(Color(hex: data.loadLevel.color))
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Dashboard Metric Card
struct DashboardMetricCard: View {
    let type: HealthMetricType
    let value: Double
    var subtitle: String? = nil
    
    var formattedValue: String { type.displayValue(value) }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: type.icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color(hex: type.color))
                
                Spacer()
                
                Text(type.rawValue.uppercased())
                    .scaledFont(size: 9, weight: .bold, design: .rounded)
                    .foregroundColor(.secondary)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(formattedValue)
                        .scaledFont(size: 20, weight: .bold, design: .rounded)
                        .foregroundColor(.primary)
                    
                    if type != .sleep {
                        Text(type.unit)
                            .scaledFont(size: 11, weight: .semibold, design: .rounded)
                            .foregroundColor(.secondary)
                    }
                }
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .scaledFont(size: 10, weight: .medium)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard()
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
                        .fill(Color.activityGreen.opacity(0.15))
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: workout.activityIcon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color.activityGreen)
                }
                
                // Info
                VStack(alignment: .leading, spacing: 3) {
                    Text(workout.activityName)
                        .scaledFont(size: 15, weight: .semibold, design: .rounded)
                        .foregroundColor(.primary)
                    
                    Text(workout.startDate, format: .dateTime.month().day().hour().minute())
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Stats
                VStack(alignment: .trailing, spacing: 3) {
                    Text(workout.durationFormatted)
                        .scaledFont(size: 15, weight: .bold, design: .rounded)
                        .foregroundColor(.primary)
                    
                    Text("\(Int(workout.calories)) kcal")
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundColor(Color.ringMove)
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
