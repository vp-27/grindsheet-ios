import SwiftUI
import Charts
import Auth

struct AnalyzeView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var healthViewModel: HealthViewModel
    
    @State private var selectedTimeframe: AnalyticsTimeframe = .month
    @State private var selectedCompareExercise1: Exercise?
    @State private var selectedCompareExercise2: Exercise?
    @State private var showCompareSheet = false
    @State private var showProfileSheet = false
    
    enum AnalyticsTimeframe: String, CaseIterable {
        case week = "Week"
        case month = "Month"
        case threeMonths = "3 Months"
        case year = "Year"
        
        var days: Int {
            switch self {
            case .week: return 7
            case .month: return 30
            case .threeMonths: return 90
            case .year: return 365
            }
        }
    }
    
    // MARK: - Computed Properties
    
    // Personal Records - All time PRs grouped by exercise
    private var personalRecords: [ExerciseRecord] {
        var records: [ExerciseRecord] = []
        
        for exercise in appViewModel.exercises {
            let logs = appViewModel.exerciseLogs.filter { $0.exerciseId == exercise.id }
            guard !logs.isEmpty else { continue }
            
            let maxWeight = logs.max(by: { $0.weight < $1.weight })!
            let categoryIndex = appViewModel.categories.firstIndex { $0.id == exercise.categoryId } ?? 0
            
            // Check if this PR was achieved recently (within last 7 days)
            let isRecent = Calendar.current.dateComponents([.day], from: maxWeight.timestamp, to: Date()).day ?? 30 <= 7
            
            records.append(ExerciseRecord(
                exercise: exercise,
                weight: maxWeight.weight,
                date: maxWeight.timestamp,
                categoryIndex: categoryIndex,
                isRecent: isRecent
            ))
        }
        
        return records.sorted { $0.weight > $1.weight }
    }
    
    // Total volume (weight x sets) for timeframe
    private var totalVolume: Double {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -selectedTimeframe.days, to: Date())!
        return appViewModel.exerciseLogs
            .filter { $0.timestamp >= cutoffDate }
            .reduce(0) { $0 + $1.weight }
    }
    
    // Previous period volume for comparison
    private var previousPeriodVolume: Double {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -selectedTimeframe.days, to: Date())!
        let previousCutoff = Calendar.current.date(byAdding: .day, value: -selectedTimeframe.days, to: cutoffDate)!
        return appViewModel.exerciseLogs
            .filter { $0.timestamp >= previousCutoff && $0.timestamp < cutoffDate }
            .reduce(0) { $0 + $1.weight }
    }
    
    // Workout count for timeframe
    private var workoutCount: Int {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -selectedTimeframe.days, to: Date())!
        let dates = Set(appViewModel.exerciseLogs
            .filter { $0.timestamp >= cutoffDate }
            .map { Calendar.current.startOfDay(for: $0.timestamp) })
        return dates.count
    }
    
    // Previous period workout count
    private var previousWorkoutCount: Int {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -selectedTimeframe.days, to: Date())!
        let previousCutoff = Calendar.current.date(byAdding: .day, value: -selectedTimeframe.days, to: cutoffDate)!
        let dates = Set(appViewModel.exerciseLogs
            .filter { $0.timestamp >= previousCutoff && $0.timestamp < cutoffDate }
            .map { Calendar.current.startOfDay(for: $0.timestamp) })
        return dates.count
    }
    
    // Category distribution for pie chart
    private var categoryDistribution: [CategoryStat] {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -selectedTimeframe.days, to: Date())!
        var stats: [UUID: Int] = [:]
        
        for log in appViewModel.exerciseLogs.filter({ $0.timestamp >= cutoffDate }) {
            if let exercise = appViewModel.exercises.first(where: { $0.id == log.exerciseId }) {
                stats[exercise.categoryId, default: 0] += 1
            }
        }
        
        return appViewModel.categories.enumerated().compactMap { index, category in
            guard let count = stats[category.id], count > 0 else { return nil }
            return CategoryStat(
                category: category,
                count: count,
                color: Color.categoryColor(for: index)
            )
        }.sorted { $0.count > $1.count }
    }
    
    // Weekly consistency (last 8 weeks)
    private var weeklyConsistency: [WeekStat] {
        var weeks: [WeekStat] = []
        let calendar = Calendar.current
        
        for weekOffset in 0..<8 {
            let weekStart = calendar.date(byAdding: .weekOfYear, value: -weekOffset, to: Date())!
            let startOfWeek = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: weekStart))!
            let endOfWeek = calendar.date(byAdding: .day, value: 7, to: startOfWeek)!
            
            let count = Set(appViewModel.exerciseLogs
                .filter { $0.timestamp >= startOfWeek && $0.timestamp < endOfWeek }
                .map { calendar.startOfDay(for: $0.timestamp) }
            ).count
            
            weeks.append(WeekStat(weekStart: startOfWeek, workoutDays: count))
        }
        
        return weeks.reversed()
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    // Timeframe Picker
                    timeframePicker
                    
                    // Overview Stats Cards
                    overviewSection
                    
                    // Personal Records
                    personalRecordsSection
                    
                    // Category Breakdown
                    categoryBreakdownSection
                    
                    // Weekly Consistency
                    consistencySection
                    
                    // Exercise Comparison
                    comparisonSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 100)
            }
            .themeBackground(.brandTeal)
            .navigationTitle("Analyze")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
            }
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
            .sheet(isPresented: $showCompareSheet) {
                ExerciseComparisonSheet(
                    exercises: appViewModel.exercises,
                    categories: appViewModel.categories,
                    logs: appViewModel.exerciseLogs,
                    exercise1: $selectedCompareExercise1,
                    exercise2: $selectedCompareExercise2
                )
            }
            .sheet(isPresented: $showProfileSheet) {
                ProfileView()
                    .environmentObject(authViewModel)
                    .environmentObject(appViewModel)
                    .environmentObject(healthViewModel)
            }
        }
    }
    
    // MARK: - Timeframe Picker
    private var timeframePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(AnalyticsTimeframe.allCases, id: \.self) { timeframe in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            selectedTimeframe = timeframe
                        }
                    } label: {
                        Text(timeframe.rawValue)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(selectedTimeframe == timeframe ? .white : .primary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(
                                Capsule()
                                    .fill(selectedTimeframe == timeframe ? Color.brandTeal : Color(UIColor.tertiarySystemFill))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }
    
    // MARK: - Overview Section
    private var overviewSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AnalyticsSectionHeader(icon: "chart.bar.fill", title: "Overview")
            
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                // Total Volume Card
                OverviewStatCard(
                    icon: "scalemass.fill",
                    title: "Volume",
                    value: formatWeight(totalVolume),
                    subtitle: "lbs lifted",
                    trend: previousPeriodVolume > 0 ? ((totalVolume - previousPeriodVolume) / previousPeriodVolume) * 100 : nil,
                    color: .brandTeal
                )
                
                // Workout Count Card
                OverviewStatCard(
                    icon: "figure.strengthtraining.traditional",
                    title: "Workouts",
                    value: "\(workoutCount)",
                    subtitle: "sessions",
                    trend: previousWorkoutCount > 0 ? Double(workoutCount - previousWorkoutCount) / Double(previousWorkoutCount) * 100 : nil,
                    color: Color(hex: "32D74B")
                )
                
                // Exercises Logged
                let exercisesLogged = Set(appViewModel.exerciseLogs
                    .filter { $0.timestamp >= Calendar.current.date(byAdding: .day, value: -selectedTimeframe.days, to: Date())! }
                    .map { $0.exerciseId }
                ).count
                
                OverviewStatCard(
                    icon: "dumbbell.fill",
                    title: "Exercises",
                    value: "\(exercisesLogged)",
                    subtitle: "unique",
                    trend: nil,
                    color: Color(hex: "5AC8FA")
                )
                
                // Average per Session
                let avgPerSession = workoutCount > 0 ? totalVolume / Double(workoutCount) : 0
                
                OverviewStatCard(
                    icon: "arrow.up.right",
                    title: "Avg/Session",
                    value: formatWeight(avgPerSession),
                    subtitle: "lbs",
                    trend: nil,
                    color: Color(hex: "AF52DE")
                )
            }
        }
    }
    
    // MARK: - Personal Records Section
    private var personalRecordsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                AnalyticsSectionHeader(icon: "trophy.fill", title: "Personal Records")
                Spacer()
                Text("\(personalRecords.count) PRs")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            
            if personalRecords.isEmpty {
                EmptyAnalyticsCard(
                    icon: "trophy",
                    message: "Log workouts to see your personal records"
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(personalRecords.prefix(5)) { record in
                        PRRow(record: record)
                        
                        if record.id != personalRecords.prefix(5).last?.id {
                            Divider()
                                .padding(.leading, 52)
                        }
                    }
                }
                .background(Color(UIColor.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                
                if personalRecords.count > 5 {
                    NavigationLink {
                        AllPRsView(records: personalRecords)
                    } label: {
                        HStack {
                            Text("View All \(personalRecords.count) Records")
                                .font(.system(size: 15, weight: .medium))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundColor(.brandTeal)
                        .padding(.vertical, 12)
                    }
                }
            }
        }
    }
    
    // MARK: - Category Breakdown Section
    private var categoryBreakdownSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AnalyticsSectionHeader(icon: "chart.pie.fill", title: "Category Breakdown")
            
            if categoryDistribution.isEmpty {
                EmptyAnalyticsCard(
                    icon: "chart.pie",
                    message: "Log workouts to see category distribution"
                )
            } else {
                VStack(spacing: 16) {
                    // Donut Chart
                    ZStack {
                        ForEach(Array(categoryDistribution.enumerated()), id: \.element.id) { index, stat in
                            let total = categoryDistribution.reduce(0) { $0 + $1.count }
                            let startAngle = categoryDistribution.prefix(index).reduce(0.0) { $0 + (Double($1.count) / Double(total)) * 360 }
                            let endAngle = startAngle + (Double(stat.count) / Double(total)) * 360
                            
                            DonutSegment(
                                startAngle: .degrees(startAngle - 90),
                                endAngle: .degrees(endAngle - 90),
                                color: stat.color
                            )
                        }
                        
                        // Center label
                        VStack(spacing: 2) {
                            Text("\(categoryDistribution.reduce(0) { $0 + $1.count })")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                            Text("Total")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(height: 160)
                    .padding(.vertical, 8)
                    
                    // Legend
                    VStack(spacing: 8) {
                        ForEach(categoryDistribution) { stat in
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(stat.color)
                                    .frame(width: 12, height: 12)
                                
                                Text(stat.category.name)
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundColor(.primary)
                                
                                Spacer()
                                
                                Text("\(stat.count)")
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundColor(.secondary)
                                
                                let total = categoryDistribution.reduce(0) { $0 + $1.count }
                                let percent = Double(stat.count) / Double(total) * 100
                                Text(String(format: "%.0f%%", percent))
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                                    .frame(width: 40, alignment: .trailing)
                            }
                        }
                    }
                }
                .padding(16)
                .background(Color(UIColor.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
    
    // MARK: - Consistency Section
    private var consistencySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AnalyticsSectionHeader(icon: "calendar", title: "Weekly Consistency")
            
            VStack(spacing: 16) {
                // Bar Chart
                Chart(weeklyConsistency) { week in
                    BarMark(
                        x: .value("Week", week.weekLabel),
                        y: .value("Days", week.workoutDays)
                    )
                    .foregroundStyle(week.workoutDays >= 3 ? Color.brandTeal.gradient : Color.secondary.opacity(0.4).gradient)
                    .cornerRadius(4)
                }
                .frame(height: 120)
                .chartYScale(domain: 0...7)
                .chartYAxis {
                    AxisMarks(values: [0, 3, 7]) { value in
                        AxisValueLabel()
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4]))
                            .foregroundStyle(Color.secondary.opacity(0.3))
                    }
                }
                .chartXAxis {
                    AxisMarks { value in
                        AxisValueLabel()
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                
                // Stats row
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Avg Days/Week")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        let avg = weeklyConsistency.isEmpty ? 0 : Double(weeklyConsistency.reduce(0) { $0 + $1.workoutDays }) / Double(weeklyConsistency.count)
                        Text(String(format: "%.1f", avg))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                    }
                    
                    Divider()
                        .frame(height: 40)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Best Week")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        Text("\(weeklyConsistency.max(by: { $0.workoutDays < $1.workoutDays })?.workoutDays ?? 0) days")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                    }
                    
                    Spacer()
                }
            }
            .padding(16)
            .background(Color(UIColor.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
    
    // MARK: - Comparison Section
    private var comparisonSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AnalyticsSectionHeader(icon: "arrow.left.arrow.right", title: "Compare Exercises")
            
            Button {
                showCompareSheet = true
            } label: {
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .fill(Color.brandTeal.opacity(0.15))
                            .frame(width: 48, height: 48)
                        
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.brandTeal)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Compare Progress")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.primary)
                        Text("Select two exercises to compare")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.secondary.opacity(0.5))
                }
                .padding(16)
                .background(Color(UIColor.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
    
    // MARK: - Helpers
    private func formatWeight(_ weight: Double) -> String {
        if weight >= 1000 {
            return String(format: "%.1fk", weight / 1000)
        }
        return String(format: "%.0f", weight)
    }
}

// MARK: - Supporting Views

struct AnalyticsSectionHeader: View {
    let icon: String
    let title: String
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(.brandTeal)
            
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.secondary)
                .textCase(.uppercase)
        }
    }
}

struct OverviewStatCard: View {
    let icon: String
    let title: String
    let value: String
    let subtitle: String
    let trend: Double?
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(color)
                    .frame(width: 32, height: 32)
                    .background(color.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                
                Spacer()
                
                if let trend = trend {
                    HStack(spacing: 2) {
                        Image(systemName: trend >= 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(.system(size: 10, weight: .bold))
                        Text(String(format: "%.0f%%", abs(trend)))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(trend >= 0 ? .positiveGain : .negativeGain)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(trend >= 0 ? Color.positiveGain.opacity(0.15) : Color.negativeGain.opacity(0.15))
                    )
                }
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct EmptyAnalyticsCard: View {
    let icon: String
    let message: String
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 32))
                .foregroundColor(.secondary.opacity(0.5))
            
            Text(message)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct PRRow: View {
    let record: ExerciseRecord
    
    var body: some View {
        HStack(spacing: 14) {
            // Trophy with category color
            ZStack {
                Circle()
                    .fill(Color.categoryColor(for: record.categoryIndex).opacity(0.15))
                    .frame(width: 40, height: 40)
                
                Image(systemName: record.isRecent ? "trophy.fill" : "trophy")
                    .font(.system(size: 16))
                    .foregroundColor(Color.categoryColor(for: record.categoryIndex))
            }
            
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(record.exercise.name)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.primary)
                    
                    if record.isRecent {
                        Text("NEW")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(Color.brandTeal)
                            )
                    }
                }
                
                Text(record.date.formattedRelative())
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Text("\(Int(record.weight)) lbs")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(Color.categoryColor(for: record.categoryIndex))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

struct DonutSegment: View {
    let startAngle: Angle
    let endAngle: Angle
    let color: Color
    
    var body: some View {
        GeometryReader { geometry in
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let radius = min(geometry.size.width, geometry.size.height) / 2
            let innerRadius = radius * 0.6
            
            Path { path in
                path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
                path.addArc(center: center, radius: innerRadius, startAngle: endAngle, endAngle: startAngle, clockwise: true)
                path.closeSubpath()
            }
            .fill(color)
        }
    }
}

// MARK: - All PRs View
struct AllPRsView: View {
    let records: [ExerciseRecord]
    
    var body: some View {
        List {
            ForEach(records) { record in
                PRRow(record: record)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .navigationTitle("All Personal Records")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Exercise Comparison Sheet
struct ExerciseComparisonSheet: View {
    let exercises: [Exercise]
    let categories: [Category]
    let logs: [ExerciseLog]
    @Binding var exercise1: Exercise?
    @Binding var exercise2: Exercise?
    @Environment(\.dismiss) var dismiss
    
    @State private var localExercise1: Exercise?
    @State private var localExercise2: Exercise?
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // Exercise Pickers
                VStack(spacing: 16) {
                    ExercisePicker(
                        label: "Exercise 1",
                        selection: $localExercise1,
                        exercises: exercises,
                        categories: categories,
                        color: .brandTeal
                    )
                    
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    ExercisePicker(
                        label: "Exercise 2",
                        selection: $localExercise2,
                        exercises: exercises,
                        categories: categories,
                        color: Color(hex: "5AC8FA")
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                
                // Comparison Chart
                if let ex1 = localExercise1, let ex2 = localExercise2 {
                    ComparisonChart(
                        exercise1: ex1,
                        exercise2: ex2,
                        logs: logs
                    )
                    .padding(.horizontal, 20)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary.opacity(0.5))
                        
                        Text("Select two exercises to compare")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                
                Spacer()
            }
            .navigationTitle("Compare Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        exercise1 = localExercise1
                        exercise2 = localExercise2
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            localExercise1 = exercise1
            localExercise2 = exercise2
        }
    }
}

struct ExercisePicker: View {
    let label: String
    @Binding var selection: Exercise?
    let exercises: [Exercise]
    let categories: [Category]
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
            
            Menu {
                ForEach(categories) { category in
                    let categoryExercises = exercises.filter { $0.categoryId == category.id }
                    if !categoryExercises.isEmpty {
                        Section(category.name) {
                            ForEach(categoryExercises) { exercise in
                                Button {
                                    selection = exercise
                                } label: {
                                    HStack {
                                        Text(exercise.name)
                                        if selection?.id == exercise.id {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            } label: {
                HStack {
                    Text(selection?.name ?? "Select exercise")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(selection != nil ? .primary : .secondary)
                    
                    Spacer()
                    
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(14)
                .background(Color(UIColor.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selection != nil ? color.opacity(0.5) : Color.clear, lineWidth: 2)
                )
            }
        }
    }
}

struct ComparisonChart: View {
    let exercise1: Exercise
    let exercise2: Exercise
    let logs: [ExerciseLog]
    
    var chartData: [(exercise: String, date: Date, weight: Double)] {
        var data: [(String, Date, Double)] = []
        
        let logs1 = logs.filter { $0.exerciseId == exercise1.id }.sorted { $0.timestamp < $1.timestamp }
        let logs2 = logs.filter { $0.exerciseId == exercise2.id }.sorted { $0.timestamp < $1.timestamp }
        
        for log in logs1.suffix(10) {
            data.append((exercise1.name, log.timestamp, log.weight))
        }
        
        for log in logs2.suffix(10) {
            data.append((exercise2.name, log.timestamp, log.weight))
        }
        
        return data
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Stats comparison
            HStack(spacing: 16) {
                ComparisonStatBox(
                    exerciseName: exercise1.name,
                    logs: logs.filter { $0.exerciseId == exercise1.id },
                    color: .brandTeal
                )
                
                ComparisonStatBox(
                    exerciseName: exercise2.name,
                    logs: logs.filter { $0.exerciseId == exercise2.id },
                    color: Color(hex: "5AC8FA")
                )
            }
            
            // Chart
            if !chartData.isEmpty {
                Chart(chartData, id: \.date) { item in
                    LineMark(
                        x: .value("Date", item.date),
                        y: .value("Weight", item.weight)
                    )
                    .foregroundStyle(by: .value("Exercise", item.exercise))
                    
                    PointMark(
                        x: .value("Date", item.date),
                        y: .value("Weight", item.weight)
                    )
                    .foregroundStyle(by: .value("Exercise", item.exercise))
                }
                .chartForegroundStyleScale([
                    exercise1.name: Color.brandTeal,
                    exercise2.name: Color(hex: "5AC8FA")
                ])
                .frame(height: 200)
                .padding(.top, 8)
            }
        }
        .padding(16)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct ComparisonStatBox: View {
    let exerciseName: String
    let logs: [ExerciseLog]
    let color: Color
    
    var maxWeight: Double {
        logs.max(by: { $0.weight < $1.weight })?.weight ?? 0
    }
    
    var latestWeight: Double {
        logs.sorted { $0.timestamp > $1.timestamp }.first?.weight ?? 0
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                
                Text(exerciseName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text("PR: \(Int(maxWeight)) lbs")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.primary)
                
                Text("Current: \(Int(latestWeight)) lbs")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: - Data Models

struct ExerciseRecord: Identifiable {
    let id = UUID()
    let exercise: Exercise
    let weight: Double
    let date: Date
    let categoryIndex: Int
    let isRecent: Bool
}

struct CategoryStat: Identifiable {
    let id = UUID()
    let category: Category
    let count: Int
    let color: Color
}

struct WeekStat: Identifiable {
    let id = UUID()
    let weekStart: Date
    let workoutDays: Int
    
    var weekLabel: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d"
        return formatter.string(from: weekStart)
    }
}
