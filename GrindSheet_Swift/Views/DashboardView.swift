import SwiftUI
import Supabase
import Charts

struct DashboardView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    
    @State private var selectedCategoryId: UUID?
    @State private var timeframe: AppViewModel.Timeframe = .twoWeeks
    @State private var searchQuery: String = ""
    @State private var chartScrubData: ChartScrubData?
    @State private var isSearchExpanded: Bool = false
    @FocusState private var isSearchFocused: Bool
    
    // Streak calculation
    var streakInfo: (streak: Int, hasLoggedToday: Bool) {
        let logs = appViewModel.exerciseLogs
        let dates = Set(logs.map { Calendar.current.startOfDay(for: $0.timestamp) }).sorted(by: >)
        
        guard !dates.isEmpty else { return (0, false) }
        
        let today = Calendar.current.startOfDay(for: Date())
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!
        
        let hasLoggedToday = dates.contains(today)
        
        // If no log today or yesterday, streak is 0
        guard dates.contains(today) || dates.contains(yesterday) else { return (0, false) }
        
        var streak = 0
        var checkDate = hasLoggedToday ? today : yesterday
        
        while dates.contains(checkDate) {
            streak += 1
            checkDate = Calendar.current.date(byAdding: .day, value: -1, to: checkDate)!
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
                LazyVStack(alignment: .leading, spacing: 24) {
                    // Header + Chart section - tooltip replaces header when scrubbing
                    VStack(alignment: .leading, spacing: 24) {
                        // Show either the tooltip OR the header (not both stacked)
                        if let scrubData = chartScrubData {
                            scrubTooltipOverlay(scrubData: scrubData)
                                .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                        } else {
                            // Header
                            headerSection
                                .padding(.top, 8)
                                .transition(.opacity)
                        }
                        
                        // Progress Chart (always visible)
                        chartSection
                    }
                    .animation(.easeInOut(duration: 0.2), value: chartScrubData != nil)
                    
                    // Category Filter
                    categoryFilterSection
                        .padding(.top, 8)
                    
                    // Exercise Grid
                    exerciseGridSection
                }
                .padding(.bottom, 100)
            }
            .background(Color(UIColor.systemBackground))
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
            }
        }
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
    
    // Dynamic title based on category selection
    private var progressTitle: String {
        if let categoryId = selectedCategoryId,
           let category = appViewModel.categories.first(where: { $0.id == categoryId }) {
            return "\(category.name) Progress"
        }
        return "Overall Progress"
    }
    
    // Dynamic color based on category selection
    private var progressTitleColor: Color {
        if let categoryId = selectedCategoryId {
            let index = appViewModel.categories.firstIndex { $0.id == categoryId } ?? 0
            return Color.categoryColor(for: index)
        }
        return .primary
    }
    
    // MARK: - Header Section
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: Title + Streak
            HStack(alignment: .center) {
                Text(progressTitle)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(progressTitleColor)
                
                Spacer()
                
                StreakBadge(streak: streakInfo.streak, hasLoggedToday: streakInfo.hasLoggedToday)
            }
            
            // Bottom row: Percentage + Timeframe picker
            HStack(alignment: .center) {
                if let gain = chartPercentGain {
                    Text(gain.signedPercentage)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                }
                
                Spacer()
                
                TimeframePicker(selection: $timeframe)
                    .frame(width: 140)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }
    
    // MARK: - Chart Section
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Chart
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
    
    // MARK: - Category Filter Section
    private var categoryFilterSection: some View {
        VStack(spacing: 12) {
            // Unified scrollable segment picker (iOS native style with colors)
            let categoryItems: [ScrollableSegmentPicker<UUID>.SegmentItem] = appViewModel.categories.enumerated().map { index, category in
                ScrollableSegmentPicker<UUID>.SegmentItem(
                    id: category.id,
                    title: category.name,
                    color: Color.categoryColor(for: index)
                )
            }
            
            ZStack {
                // Category selector (hidden when search is expanded)
                HStack(spacing: 12) {
                    ScrollableSegmentPicker<UUID>(
                        items: categoryItems,
                        selection: $selectedCategoryId,
                        showAllOption: true,
                        allOptionTitle: "All"
                    )
                    
                    // Search button
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            isSearchExpanded = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            isSearchFocused = true
                        }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                            .frame(width: 36, height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(UIColor.secondarySystemBackground))
                            )
                    }
                }
                .opacity(isSearchExpanded ? 0 : 1)
                
                // Expanded search bar overlay
                if isSearchExpanded {
                    HStack(spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.secondary)
                                .font(.system(size: 16))
                            
                            TextField("Search exercises...", text: $searchQuery)
                                .focused($isSearchFocused)
                                .submitLabel(.search)
                            
                            if !searchQuery.isEmpty {
                                Button {
                                    searchQuery = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.secondary)
                                        .font(.system(size: 16))
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(UIColor.secondarySystemBackground))
                        )
                        
                        Button("Cancel") {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                isSearchExpanded = false
                                isSearchFocused = false
                                searchQuery = ""
                            }
                        }
                        .foregroundColor(.accentColor)
                        .font(.system(size: 16, weight: .medium))
                    }
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .move(edge: .trailing)),
                        removal: .opacity.combined(with: .move(edge: .trailing))
                    ))
                }
            }
            .padding(.horizontal, 20)
        }
    }
    
    // MARK: - Exercise Grid Section
    private var exerciseGridSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if exerciseProgressItems.isEmpty {
                EmptyStateView(
                    icon: searchQuery.isEmpty ? "dumbbell.fill" : "magnifyingglass",
                    title: searchQuery.isEmpty ? "No Progress Data Yet" : "No Results",
                    message: searchQuery.isEmpty ?
                        "Start logging your workouts to see progress!" :
                        "No exercises match \"\(searchQuery)\""
                )
                .padding(.horizontal, 20)
            } else {
                // Apple Health style - single column list
                VStack(spacing: 10) {
                    ForEach(exerciseProgressItems) { item in
                        let categoryIndex = appViewModel.categories.firstIndex { $0.id == item.exercise.categoryId } ?? 0
                        let color = Color.categoryColor(for: categoryIndex)
                        
                        NavigationLink(destination: ExerciseSpecificView(exercise: item.exercise)) {
                            ExerciseCard(
                                exerciseName: item.exercise.name,
                                weight: item.currentWeight,
                                categoryColor: color,
                                percentGain: item.percentGain,
                                isPR: item.isPR,
                                timestamp: item.lastLogTimestamp,
                                miniChartData: item.miniChartData.isEmpty ? nil : item.miniChartData
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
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
