import SwiftUI
import Charts
import Auth

struct ExerciseDetailView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) var dismiss
    
    let exercise: Exercise
    
    @State private var timeframe: AppViewModel.Timeframe = .oneMonth
    @State private var showLogSheet = false
    @State private var editingLog: ExerciseLog? = nil
    @State private var logToDelete: ExerciseLog? = nil
    @State private var showDeleteConfirmation = false
    
    // Chart scrubbing state
    @State private var selectedChartPoint: ProgressChartDataPoint? = nil
    @State private var scrubHaptics = ScrubHaptics()
    @State private var clearSelectionTask: Task<Void, Never>?
    
    // Get category for this exercise
    private var category: Category? {
        appViewModel.categories.first { $0.id == exercise.categoryId }
    }
    
    // Get category color
    private var categoryColor: Color {
        guard let category = category else { return .primary }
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
                // Progress Chart (edge-to-edge)
                chartSection
                
                // Stats Card
                statsSection
                    .padding(.horizontal, 20)
                
                // Recent History
                historySection
                    .padding(.horizontal, 20)
            }
            .padding(.bottom, 100)
        }
        .themeBackground(categoryColor)
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { showLogSheet = true }) {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(categoryColor)
                }
            }
        }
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
            // Header with percentage gain and timeframe picker (matching Dashboard style)
            HStack(alignment: .center) {
                if let gain = timeframeGain {
                    Text(gain.signedPercentage)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                }
                
                Spacer()
                
                TimeframePicker(selection: $timeframe)
                    .frame(width: 140)
            }
            .padding(.horizontal, 20)
            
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
                .padding(.horizontal, 20)
                .categoryCard(color: categoryColor, cornerRadius: 16)
            } else {
                // Chart with scrubbing
                let sortedChartData = chartData.sorted { $0.date < $1.date }
                
                Chart {
                    ForEach(chartData) { point in
                        let yValue = point.weight ?? 0
                        let isSelected = selectedChartPoint?.id == point.id
                        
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
                        .foregroundStyle(isSelected ? .white : categoryColor)
                        .symbolSize(isSelected ? 120 : 50)
                    }
                    
                    // Selection indicator line
                    if let selected = selectedChartPoint, let weight = selected.weight {
                        RuleMark(x: .value("Selected", selected.date))
                            .foregroundStyle(categoryColor.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 3]))
                        
                        PointMark(
                            x: .value("Date", selected.date),
                            y: .value("Weight", weight)
                        )
                        .foregroundStyle(categoryColor)
                        .symbolSize(180)
                        
                        PointMark(
                            x: .value("Date", selected.date),
                            y: .value("Weight", weight)
                        )
                        .foregroundStyle(.white)
                        .symbolSize(80)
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
                .chartOverlay { proxy in
                    GeometryReader { geometry in
                        Rectangle()
                            .fill(Color.clear)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        // A new touch cancels any pending "clear selection" from the last one
                                        if clearSelectionTask != nil {
                                            clearSelectionTask?.cancel()
                                            clearSelectionTask = nil
                                        }
                                        if selectedChartPoint == nil { scrubHaptics.begin() }
                                        
                                        // Find the closest data point to the finger
                                        guard let date: Date = proxy.value(atX: value.location.x),
                                              let point = sortedChartData.min(by: {
                                                  abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
                                              }) else { return }
                                        
                                        // Throttled tick, only when the highlighted point actually changes
                                        scrubHaptics.move(to: point.id)
                                        if selectedChartPoint?.id != point.id {
                                            selectedChartPoint = point
                                        }
                                    }
                                    .onEnded { _ in
                                        scrubHaptics.end()
                                        // Keep the selection visible briefly, then clear (cancellable)
                                        clearSelectionTask = Task { @MainActor in
                                            try? await Task.sleep(for: .seconds(1.5))
                                            guard !Task.isCancelled else { return }
                                            withAnimation(.easeOut(duration: 0.3)) {
                                                selectedChartPoint = nil
                                            }
                                        }
                                    }
                            )
                    }
                }
                .frame(height: 200)
                .padding(.vertical, 16)
                .padding(.trailing, 16)
            }
        }
    }
    
    // MARK: - Stats Section
    private var statsSection: some View {
        HStack(spacing: 16) {
            // Current Weight Card - shows selected point when scrubbing
            if let selected = selectedChartPoint, let weight = selected.weight {
                // Show selected point data
                ScrubbableStatCard(
                    date: selected.date,
                    weight: weight,
                    color: categoryColor
                )
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            } else {
                // Default current weight
                StatValueCard(
                    label: "Current",
                    value: progress?.currentWeight ?? 0,
                    color: categoryColor
                )
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
            
            // Personal Record Card
            StatValueCard(
                label: "Record",
                value: progress?.personalRecord ?? 0,
                color: .orange,
                icon: "trophy.fill"
            )
        }
        .animation(.easeInOut(duration: 0.2), value: selectedChartPoint?.id)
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
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(categoryColor.opacity(0.2), lineWidth: 1)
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
                        .listRowBackground(Color.clear)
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
                .scrollContentBackground(.hidden)
                .scrollDisabled(true)
                .frame(minHeight: CGFloat(min(exerciseLogs.count, 10)) * 80)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(categoryColor.opacity(0.2), lineWidth: 1)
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
        .categoryCard(color: color, cornerRadius: 16)
    }
}

// MARK: - Scrubbable Stat Card (shows date and weight when scrubbing chart)
struct ScrubbableStatCard: View {
    let date: Date
    let weight: Double
    let color: Color
    
    var body: some View {
        VStack(spacing: 8) {
            // Date instead of label
            HStack(spacing: 6) {
                Image(systemName: "hand.point.up.fill")
                    .font(.system(size: 11))
                    .foregroundColor(color)
                Text(date, format: .dateTime.month(.abbreviated).day().year())
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(color)
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(weight, specifier: "%.0f")")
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
                .fill(color.opacity(0.15))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(color.opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Exercise Detail Log Row (consistent with History page)
struct ExerciseDetailLogRow: View {
    let log: ExerciseLog
    let categoryColor: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Date/time row
            HStack {
                Text(log.timestamp, format: .dateTime.month(.abbreviated).day())
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(categoryColor)
                
                Spacer()
                
                Text(log.timestamp, format: .dateTime.hour().minute())
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            
            // Weight row
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(log.weight.formatted())
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text("lbs")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
            }
            
            // Note (full display, not truncated)
            if let note = log.note, !note.isEmpty {
                Text(note)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(UIColor.tertiarySystemFill))
                    )
            }
        }
        .padding(14)
    }
}
