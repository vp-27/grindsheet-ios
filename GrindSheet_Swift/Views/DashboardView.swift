import SwiftUI
import Supabase
import Charts

struct DashboardView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    
    @State private var selectedCategoryId: UUID?
    @State private var timeframe: AppViewModel.Timeframe = .twoWeeks
    @State private var searchQuery: String = ""
    @State private var showSearch: Bool = false
    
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
    
    // Weekly category completion
    var weeklyCategories: [(category: Category, isCompleted: Bool, color: Color)] {
        let now = Date()
        let startOfWeek = Calendar.current.date(from: Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) ?? now
        
        return appViewModel.categories.enumerated().map { index, category in
            let categoryExercises = appViewModel.exercises.filter { $0.categoryId == category.id }.map { $0.id }
            let hasActivity = appViewModel.exerciseLogs.contains { log in
                categoryExercises.contains(log.exerciseId) && log.timestamp >= startOfWeek
            }
            return (category, hasActivity, Color.categoryColor(for: index))
        }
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
                    // Header
                    headerSection
                        .padding(.top, 8)
                    
                    // Progress Chart
                    chartSection
                    
                    // Weekly Focus
                    weeklyFocusSection
                        .padding(.top, 4)
                    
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
    
    // MARK: - Header Section
    private var headerSection: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                if let user = authViewModel.user {
                    Text("Welcome back,")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    Text(extractString(from: user.userMetadata["name"]) ?? "Lifter")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.primary)
                }
            }
            
            Spacer()
            
            StreakBadge(streak: streakInfo.streak, hasLoggedToday: streakInfo.hasLoggedToday)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }
    
    // MARK: - Chart Section
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Chart Header - outside the chart card
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(selectedCategoryId == nil ? "Overall Progress" :
                            (appViewModel.categories.first { $0.id == selectedCategoryId }?.name ?? "Progress"))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    if let gain = chartPercentGain {
                        Text(gain.signedPercentage)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                    }
                }
                
                Spacer()
                
                TimeframePicker(selection: $timeframe)
            }
            .padding(.horizontal, 20)
            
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
                VStack {
                    ProgressChart(
                        data: chartData,
                        yAxisLabel: selectedCategoryId == nil ? "Gain %" : "Weight (lbs)",
                        isPercentage: selectedCategoryId == nil,
                        categoryColors: chartColors
                    )
                    .frame(height: 240)
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(UIColor.secondarySystemBackground))
                )
                .padding(.horizontal, 20)
            }
        }
    }
    
    // MARK: - Weekly Focus Section
    private var weeklyFocusSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weekly Focus")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)
                .padding(.horizontal, 20)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(weeklyCategories, id: \.category.id) { item in
                        WeeklyCircle(
                            categoryName: item.category.name,
                            color: item.color,
                            isCompleted: item.isCompleted,
                            hasWarning: false
                        )
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
    
    // MARK: - Category Filter Section
    private var categoryFilterSection: some View {
        VStack(spacing: 12) {
            // Filter chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    // History quick action
                    NavigationLink(destination: HistoryView()) {
                        Image(systemName: "clock.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                            .frame(width: 40, height: 36)
                            .background(Color(UIColor.tertiarySystemBackground))
                            .clipShape(Capsule())
                    }
                    
                    // Divider
                    Rectangle()
                        .fill(Color(UIColor.separator))
                        .frame(width: 1, height: 24)
                    
                    // All button
                    CategoryFilterChip(
                        title: "All",
                        isSelected: selectedCategoryId == nil,
                        color: .brandTeal,
                        action: {
                            withAnimation(.spring(response: 0.3)) {
                                selectedCategoryId = nil
                            }
                        }
                    )
                    
                    // Category buttons
                    ForEach(Array(appViewModel.categories.enumerated()), id: \.element.id) { index, category in
                        CategoryFilterChip(
                            title: category.name,
                            isSelected: selectedCategoryId == category.id,
                            color: Color.categoryColor(for: index),
                            action: {
                                withAnimation(.spring(response: 0.3)) {
                                    selectedCategoryId = category.id
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 20)
            }
            
            // Search toggle
            if showSearch {
                SearchBar(text: $searchQuery, placeholder: "Search exercises...")
                    .padding(.horizontal, 20)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
    
    // MARK: - Exercise Grid Section
    private var exerciseGridSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Section header with search toggle
            HStack {
                Text("Your Exercises")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                
                Spacer()
                
                Button(action: {
                    withAnimation(.spring(response: 0.3)) {
                        showSearch.toggle()
                        if !showSearch {
                            searchQuery = ""
                        }
                    }
                }) {
                    Image(systemName: showSearch ? "xmark.circle.fill" : "magnifyingglass")
                        .font(.system(size: 16))
                        .foregroundColor(showSearch ? .brandTeal : .secondary)
                }
            }
            .padding(.horizontal, 20)
            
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
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ], spacing: 12) {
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
