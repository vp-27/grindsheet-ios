import SwiftUI
import Charts

struct ExerciseDetailView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) var dismiss
    
    let exercise: Exercise
    
    @State private var timeframe: AppViewModel.Timeframe = .oneMonth
    @State private var showLogSheet = false
    @State private var editingLog: ExerciseLog? = nil
    @State private var logToDelete: ExerciseLog? = nil
    
    // Cached chart series (rebuilt only when the timeframe or data changes, not on every scrub tick)
    @State private var chartData: [ProgressChartDataPoint] = []
    @State private var hasLoadedChart = false
    @State private var historyRowHeights: [UUID: CGFloat] = [:]
    
    // Chart scrubbing state
    @State private var selectedChartPoint: ProgressChartDataPoint? = nil
    @State private var scrubHaptics = ScrubHaptics()
    @State private var clearSelectionTask: Task<Void, Never>?
    
    // Category colour (single source of truth lives in AppViewModel)
    private var categoryColor: Color {
        appViewModel.categoryColor(forCategoryId: exercise.categoryId)
    }
    
    // Exercise logs for this exercise, newest first
    private var exerciseLogs: [ExerciseLog] {
        appViewModel.logsByExercise[exercise.id] ?? []
    }
    
    // Progress data
    private var progress: Progress? {
        appViewModel.calculateProgress(for: exercise.id)
    }
    
    private func refreshChart() {
        chartData = appViewModel.getExerciseProgressChartData(exerciseId: exercise.id, timeframe: timeframe)
        hasLoadedChart = true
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
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { showLogSheet = true }) {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(categoryColor)
                }
                .accessibilityLabel("Log \(exercise.name)")
            }
        }
        .onAppear { refreshChart() }
        .onChange(of: timeframe) { _, _ in refreshChart() }
        .onChange(of: appViewModel.dataRevision) { _, _ in refreshChart() }
        .sheet(isPresented: $showLogSheet) {
            AddLogSheet(isPresented: $showLogSheet, preselectedExercise: exercise)
                .environmentObject(appViewModel)
                .environmentObject(authViewModel)
        }
        .logActions(editing: $editingLog, deleting: $logToDelete)
    }
    
    // MARK: - Chart Section
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header with percentage gain and timeframe picker (matching Dashboard style)
            HStack(alignment: .center) {
                if let gain = timeframeGain {
                    Text(gain.signedPercentage)
                        .scaledFont(size: 22, weight: .bold, design: .rounded)
                        .foregroundColor(gain >= 0 ? .positiveGain : .negativeGain)
                }
                
                Spacer()
                
                TimeframePicker(selection: $timeframe)
                    .frame(width: 140)
            }
            .padding(.horizontal, 20)
            
            if !hasLoadedChart {
                Color.clear.frame(height: 180)
            } else if chartData.isEmpty {
                // Empty state
                VStack(spacing: 16) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary.opacity(0.4))
                    
                    Text("No progress data yet")
                        .scaledFont(size: 16, weight: .medium)
                        .foregroundColor(.primary)
                    
                    Text("Log your first weight to start tracking!")
                        .scaledFont(size: 14)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 180)
                .padding(.horizontal, 20)
                .appCard(tint: categoryColor)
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
                    unit: appViewModel.weightUnit.symbol,
                    color: categoryColor
                )
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            } else {
                // Default current weight
                StatValueCard(
                    label: "Current",
                    value: appViewModel.weightUnit.fromLbs(progress?.currentWeight ?? 0),
                    unit: appViewModel.weightUnit.symbol,
                    color: categoryColor
                )
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
            
            // Personal Record Card
            StatValueCard(
                label: "Record",
                value: appViewModel.weightUnit.fromLbs(progress?.personalRecord ?? 0),
                unit: appViewModel.weightUnit.symbol,
                color: .orange,
                icon: "trophy.fill"
            )
        }
        .animation(.easeInOut(duration: 0.2), value: selectedChartPoint?.id)
    }
    
    // MARK: - History Section
    private var historySection: some View {
        let rows = Array(exerciseLogs.prefix(10))
        
        return VStack(alignment: .leading, spacing: 14) {
            Text("Recent History")
                .font(.brandHeading(size: 20))
                .foregroundColor(.primary)
            
            if rows.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "clock")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary.opacity(0.4))
                    
                    Text("No history yet")
                        .scaledFont(size: 15, weight: .medium)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
                .appCard(tint: categoryColor)
            } else {
                // Native List for proper swipe actions. It can't size itself inside a
                // ScrollView, so each row reports its height and the List is sized to fit.
                List {
                    ForEach(rows) { log in
                        LogEntryRow(
                            log: log,
                            title: log.timestamp.formatted(.dateTime.month(.abbreviated).day()),
                            accent: categoryColor
                        )
                        .padding(14)
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(key: LogRowHeightKey.self, value: [log.id: geo.size.height])
                            }
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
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
                .onPreferenceChange(LogRowHeightKey.self) { historyRowHeights = $0 }
                .frame(height: historyListHeight(for: rows))
                .appCard(tint: categoryColor)
                .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            }
        }
    }
    
    /// Measured height once every row has reported in; a generous estimate until then.
    private func historyListHeight(for rows: [ExerciseLog]) -> CGFloat {
        let measured = rows.compactMap { historyRowHeights[$0.id] }
        if measured.count == rows.count {
            return measured.reduce(0, +)
        }
        return rows.reduce(0) { $0 + ($1.note?.isEmpty == false ? 150 : 100) }
    }
}

private struct LogRowHeightKey: PreferenceKey {
    static var defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue()) { _, new in new }
    }
}

// MARK: - Stat Value Card
struct StatValueCard: View {
    let label: String
    let value: Double          // already in the display unit
    let unit: String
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
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundColor(.secondary)
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(WeightUnit.formatValue(value))
                    .scaledFont(size: 32, weight: .bold, design: .rounded)
                    .foregroundColor(.primary)
                Text(unit)
                    .scaledFont(size: 14)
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
    let weight: Double         // already in the display unit
    let unit: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 8) {
            // Date instead of label
            HStack(spacing: 6) {
                Image(systemName: "hand.point.up.fill")
                    .font(.system(size: 11))
                    .foregroundColor(color)
                Text(date, format: .dateTime.month(.abbreviated).day().year())
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundColor(color)
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(WeightUnit.formatValue(weight))
                    .scaledFont(size: 32, weight: .bold, design: .rounded)
                    .foregroundColor(.primary)
                Text(unit)
                    .scaledFont(size: 14)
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
