import SwiftUI
import Supabase
import Charts

struct DashboardView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var appViewModel: AppViewModel
    
    @State private var selectedCategoryId: UUID?
    @State private var timeframe: AppViewModel.Timeframe = .twoWeeks
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header & Streak
                    HStack {
                        if let user = authViewModel.user {
                            VStack(alignment: .leading) {
                                Text("Welcome back,")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                Text(user.userMetadata["name"] as? String ?? "Lifter")
                                    .font(.title)
                                    .bold()
                            }
                        }
                        Spacer()
                        StreakIndicator(logs: appViewModel.exerciseLogs)
                    }
                    .padding(.horizontal)
                    .padding(.top)
                    
                    // Category Filter
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            CategoryButton(
                                title: "All",
                                isSelected: selectedCategoryId == nil,
                                color: .primary
                            ) {
                                selectedCategoryId = nil
                            }
                            
                            ForEach(Array(appViewModel.categories.enumerated()), id: \.element.id) { index, category in
                                CategoryButton(
                                    title: category.name,
                                    isSelected: selectedCategoryId == category.id,
                                    color: Color.color(for: index)
                                ) {
                                    selectedCategoryId = category.id
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                    
                    // Main Chart
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(selectedCategoryId == nil ? "Overall Progress" : (appViewModel.categories.first(where: { $0.id == selectedCategoryId })?.name ?? "Progress"))
                                .font(.headline)
                            Spacer()
                            Picker("Timeframe", selection: $timeframe) {
                                ForEach(AppViewModel.Timeframe.allCases, id: \.self) { tf in
                                    Text(tf.rawValue).tag(tf)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 150)
                        }
                        .padding(.horizontal)
                        
                        if let categoryId = selectedCategoryId {
                            // Category Chart (Raw Weight)
                            let data = appViewModel.getCategoryProgressChartData(categoryId: categoryId, timeframe: timeframe)
                            ProgressChart(
                                data: data,
                                yAxisLabel: "Weight (lbs)",
                                isPercentage: false,
                                categoryColors: Dictionary(uniqueKeysWithValues: appViewModel.exercises.map { ($0.name, Color.blue) }) // Simplification: random colors for exercises?
                            )
                            .frame(height: 250)
                            .padding(.horizontal)
                        } else {
                            // Overall Chart (Percentage)
                            let data = appViewModel.getOverallProgressChartData(timeframe: timeframe)
                            let categoryColors = Dictionary(uniqueKeysWithValues: appViewModel.categories.enumerated().map { ($0.element.name, Color.color(for: $0.offset)) })
                            
                            ProgressChart(
                                data: data,
                                yAxisLabel: "Gain %",
                                isPercentage: true,
                                categoryColors: categoryColors
                            )
                            .frame(height: 250)
                            .padding(.horizontal)
                        }
                    }
                    
                    // Weekly Checklist (Simplified)
                    VStack(alignment: .leading) {
                        Text("Weekly Focus")
                            .font(.headline)
                            .padding(.horizontal)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 15) {
                                ForEach(Array(appViewModel.categories.enumerated()), id: \.element.id) { index, category in
                                    WeeklyCategoryCircle(
                                        category: category,
                                        color: Color.color(for: index),
                                        isCompleted: hasLogThisWeek(for: category)
                                    )
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                    
                    // Recent Activity
                    VStack(alignment: .leading) {
                        Text("Recent Activity")
                            .font(.headline)
                            .padding(.horizontal)
                        
                        if appViewModel.exerciseLogs.isEmpty {
                            Text("No recent activity.")
                                .foregroundColor(.secondary)
                                .padding()
                        } else {
                            ForEach(appViewModel.exerciseLogs.prefix(5)) { log in
                                ActivityRow(log: log, appViewModel: appViewModel)
                            }
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .navigationBarHidden(true)
            .refreshable {
                if let userId = authViewModel.user?.id {
                    await appViewModel.fetchLogs(userId: userId)
                }
            }
        }
        .onAppear {
            if let userId = authViewModel.user?.id {
                Task {
                    await appViewModel.fetchLogs(userId: userId)
                }
            }
        }
    }
    
    func hasLogThisWeek(for category: Category) -> Bool {
        let categoryExercises = appViewModel.exercises.filter { $0.categoryId == category.id }.map { $0.id }
        let now = Date()
        let startOfWeek = Calendar.current.date(from: Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) ?? now
        
        return appViewModel.exerciseLogs.contains { log in
            categoryExercises.contains(log.exerciseId) && log.timestamp >= startOfWeek
        }
    }
}

struct CategoryButton: View {
    let title: String
    let isSelected: Bool
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(isSelected ? color.opacity(0.2) : Color(UIColor.secondarySystemBackground))
                .foregroundColor(isSelected ? color : .primary)
                .cornerRadius(20)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(isSelected ? color : Color.clear, lineWidth: 1)
                )
        }
    }
}

struct WeeklyCategoryCircle: View {
    let category: Category
    let color: Color
    let isCompleted: Bool
    
    var body: some View {
        VStack {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.3), lineWidth: 3)
                    .frame(width: 50, height: 50)
                
                if isCompleted {
                    Circle()
                        .fill(color)
                        .frame(width: 50, height: 50)
                    Image(systemName: "checkmark")
                        .foregroundColor(.white)
                        .font(.system(size: 20, weight: .bold))
                }
            }
            Text(category.name)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

struct StreakIndicator: View {
    let logs: [ExerciseLog]
    
    var streak: Int {
        // Simple streak calculation: consecutive days with logs ending today or yesterday
        let dates = Set(logs.map { Calendar.current.startOfDay(for: $0.timestamp) }).sorted(by: >)
        if dates.isEmpty { return 0 }
        
        let today = Calendar.current.startOfDay(for: Date())
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!
        
        var currentStreak = 0
        var checkDate = dates.contains(today) ? today : yesterday
        
        // If no log today OR yesterday, streak is 0
        if !dates.contains(today) && !dates.contains(yesterday) {
            return 0
        }
        
        while dates.contains(checkDate) {
            currentStreak += 1
            checkDate = Calendar.current.date(byAdding: .day, value: -1, to: checkDate)!
        }
        
        return currentStreak
    }
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .foregroundColor(streak > 0 ? .orange : .gray)
            Text("\(streak)")
                .font(.headline)
                .foregroundColor(streak > 0 ? .orange : .gray)
        }
    }
}

struct ActivityRow: View {
    let log: ExerciseLog
    let appViewModel: AppViewModel
    
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(appViewModel.getExerciseName(id: log.exerciseId))
                    .font(.subheadline)
                    .fontWeight(.medium)
                Text(log.timestamp.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text("\(String(format: "%.1f", log.weight)) lbs")
                .font(.subheadline)
                .bold()
                .foregroundColor(Color(hex: "00ddc4"))
        }
        .padding()
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(12)
        .padding(.horizontal)
    }
}
