import SwiftUI
import Charts
import Auth

struct ExerciseSpecificView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) var dismiss
    
    let exercise: Exercise
    
    @State private var timeframe: AppViewModel.Timeframe = .oneMonth
    @State private var showLogSheet = false
    @State private var editingLog: ExerciseLog? = nil
    @State private var logToDelete: ExerciseLog? = nil
    @State private var showDeleteConfirmation = false
    
    // Get category for this exercise
    private var category: Category? {
        appViewModel.categories.first { $0.id == exercise.categoryId }
    }
    
    // Get category color
    private var categoryColor: Color {
        guard let category = category else { return .brandTeal }
        let index = appViewModel.categories.firstIndex(where: { $0.id == category.id }) ?? 0
        return Color.categoryColor(for: index)
    }
    
    // Exercise logs for this exercise
    private var exerciseLogs: [ExerciseLog] {
        appViewModel.exerciseLogs
            .filter { $0.exerciseId == exercise.id }
            .sorted { $0.timestamp > $1.timestamp }
    }
    
    // Progress data
    private var progress: Progress? {
        appViewModel.calculateProgress(for: exercise.id)
    }
    
    // Chart data
    private var chartData: [ProgressChartDataPoint] {
        appViewModel.getExerciseProgressChartData(exerciseId: exercise.id, timeframe: timeframe)
    }
    
    // Calculate timeframe gain
    private var timeframeGain: Double? {
        guard chartData.count >= 2 else { return nil }
        let sortedData = chartData.sorted { $0.date < $1.date }
        guard let first = sortedData.first?.weight,
              let last = sortedData.last?.weight,
              first > 0 else { return nil }
        return ((last - first) / first) * 100
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Progress Chart
                chartSection
                
                // Stats Card
                statsSection
                
                // Log Button
                logButton
                
                // Recent History
                historySection
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
        .background(Color(UIColor.systemBackground))
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showLogSheet) {
            AddLogSheet(isPresented: $showLogSheet, preselectedExercise: exercise)
                .environmentObject(appViewModel)
                .environmentObject(authViewModel)
        }
        .sheet(item: $editingLog) { log in
            EditLogSheet(
                log: log,
                exerciseName: exercise.name,
                categoryColor: categoryColor,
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
    
    // MARK: - Chart Section
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header with native picker
            HStack {
                Text("Progress")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Spacer()
                
                // Native iOS Picker
                Picker("Timeframe", selection: $timeframe) {
                    ForEach(AppViewModel.Timeframe.allCases, id: \.self) { tf in
                        Text(tf.rawValue).tag(tf)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 140)
            }
            
            if chartData.isEmpty {
                // Empty state
                VStack(spacing: 16) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary.opacity(0.4))
                    
                    Text("No progress data yet")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.primary)
                    
                    Text("Log your first weight to start tracking!")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 180)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(UIColor.secondarySystemBackground))
                )
            } else {
                // Chart
                Chart {
                    ForEach(chartData) { point in
                        let yValue = point.weight ?? 0
                        
                        AreaMark(
                            x: .value("Date", point.date),
                            y: .value("Weight", yValue)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [categoryColor.opacity(0.3), categoryColor.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .interpolationMethod(.catmullRom)
                        
                        LineMark(
                            x: .value("Date", point.date),
                            y: .value("Weight", yValue)
                        )
                        .foregroundStyle(categoryColor)
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        
                        PointMark(
                            x: .value("Date", point.date),
                            y: .value("Weight", yValue)
                        )
                        .foregroundStyle(categoryColor)
                        .symbolSize(50)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine()
                            .foregroundStyle(Color.gray.opacity(0.2))
                        AxisValueLabel()
                            .foregroundStyle(Color.secondary)
                            .font(.caption)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine()
                            .foregroundStyle(Color.gray.opacity(0.1))
                        if let date = value.as(Date.self) {
                            AxisValueLabel {
                                Text(date, format: .dateTime.month(.abbreviated).day())
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .frame(height: 200)
                .padding(16)
            }
        }
    }
    
    // MARK: - Stats Section
    private var statsSection: some View {
        HStack(spacing: 16) {
            // Current Weight Card
            StatValueCard(
                label: "Current",
                value: progress?.currentWeight ?? 0,
                color: categoryColor
            )
            
            // Personal Record Card
            StatValueCard(
                label: "Record",
                value: progress?.personalRecord ?? 0,
                color: .orange,
                icon: "trophy.fill"
            )
        }
    }
    
    // MARK: - Log Button
    private var logButton: some View {
        Button(action: { showLogSheet = true }) {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 18))
                Text("Log New Weight")
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(categoryColor)
            )
            .shadow(color: categoryColor.opacity(0.3), radius: 12, x: 0, y: 6)
        }
    }
    
    // MARK: - History Section
    private var historySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Recent History")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
            
            if exerciseLogs.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "clock")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary.opacity(0.4))
                    
                    Text("No history yet")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(UIColor.secondarySystemBackground))
                )
            } else {
                // Use native List for proper swipe actions
                List {
                    ForEach(exerciseLogs.prefix(10)) { log in
                        ExerciseDetailLogRow(
                            log: log,
                            categoryColor: categoryColor
                        )
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .listRowSeparator(.hidden)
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
                            .tint(categoryColor)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingLog = log
                        }
                    }
                }
                .listStyle(.plain)
                .scrollDisabled(true)
                .frame(minHeight: CGFloat(min(exerciseLogs.count, 10)) * 80)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(UIColor.secondarySystemBackground))
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

// MARK: - Stat Value Card
struct StatValueCard: View {
    let label: String
    let value: Double
    let color: Color
    var icon: String? = nil
    
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 12))
                        .foregroundColor(color)
                } else {
                    Circle()
                        .fill(color)
                        .frame(width: 8, height: 8)
                }
                Text(label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(value, specifier: "%.0f")")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text("lbs")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
        )
    }
}

// MARK: - Exercise Detail Log Row (consistent with History page)
struct ExerciseDetailLogRow: View {
    let log: ExerciseLog
    let categoryColor: Color
    
    var body: some View {
        HStack(spacing: 14) {
            // Category indicator
            RoundedRectangle(cornerRadius: 2)
                .fill(categoryColor)
                .frame(width: 4)
            
            VStack(alignment: .leading, spacing: 6) {
                // Weight and time row
                HStack {
                    HStack(spacing: 4) {
                        Text(log.weight.formatted())
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(categoryColor)
                        Text("lbs")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    // Date and time
                    Text(log.timestamp, format: .dateTime.month(.abbreviated).day())
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                    Text("•")
                        .foregroundColor(.secondary.opacity(0.5))
                    Text(log.timestamp, format: .dateTime.hour().minute())
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                
                // Note (full display, not truncated)
                if let note = log.note, !note.isEmpty {
                    Text(note)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(UIColor.tertiarySystemFill))
                        )
                }
            }
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemBackground))
    }
}
