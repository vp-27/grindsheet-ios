import SwiftUI

struct ExerciseDetailView: View {
    @EnvironmentObject var appViewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss

    let exercise: Exercise
    let initialTimeframe: AppViewModel.Timeframe

    @State private var showLogSheet = false
    @State private var editingLog: ExerciseLog?
    @State private var logToDelete: ExerciseLog?

    private var categoryColor: Color {
        appViewModel.categoryColor(forCategoryId: exercise.categoryId)
    }

    private var recentLogs: ArraySlice<ExerciseLog> {
        (appViewModel.logsByExercise[exercise.id] ?? []).prefix(10)
    }

    var body: some View {
        List {
            Section {
                ExerciseProgressSummary(
                    exerciseId: exercise.id,
                    color: categoryColor,
                    progress: recentLogs.isEmpty ? nil : appViewModel.calculateProgress(for: exercise.id),
                    initialTimeframe: initialTimeframe.widened(toInclude: recentLogs.first?.timestamp)
                )
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if !recentLogs.isEmpty {
                Section("Recent History") {
                    ForEach(recentLogs) { log in
                        LogEntryRow(
                            log: log,
                            title: log.timestamp.formatted(.dateTime.month(.abbreviated).day()),
                            accent: appViewModel.categoryTextColor(forCategoryId: exercise.categoryId)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture { editingLog = log }
                        .accessibilityAddTraits(.isButton)
                        .swipeActions(edge: .leading) {
                            Button("Edit", systemImage: "pencil") { editingLog = log }
                                .tint(categoryColor)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                logToDelete = log
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .categoryBackground(categoryColor)
        .contentMargins(.top, 0, for: .scrollContent)
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Log \(exercise.name)", systemImage: "plus") { showLogSheet = true }
                    .tint(.brandColor)
            }
        }
        .sheet(isPresented: $showLogSheet) {
            AddLogSheet(isPresented: $showLogSheet, preselectedExercise: exercise)
        }
        .logActions(editing: $editingLog, deleting: $logToDelete)
    }
}

/// Owns the drag state so browsing a chart doesn't invalidate the history rows below it.
private struct ExerciseProgressSummary: View {
    @EnvironmentObject private var appViewModel: AppViewModel

    let exerciseId: UUID
    let color: Color
    let progress: Progress?

    @State private var timeframe: AppViewModel.Timeframe
    @State private var chartData: [ProgressChartDataPoint] = []
    @State private var selection: Date?

    init(exerciseId: UUID, color: Color, progress: Progress?, initialTimeframe: AppViewModel.Timeframe) {
        self.exerciseId = exerciseId
        self.color = color
        self.progress = progress
        _timeframe = State(initialValue: initialTimeframe)
    }

    private var unit: WeightUnit { appViewModel.weightUnit }

    private var selectedPoint: ProgressChartDataPoint? {
        ProgressChartDataPoint.closest(to: selection, in: chartData)
    }

    var body: some View {
        let point = selectedPoint
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if let change = ProgressChartDataPoint.change(in: chartData, through: point) {
                    Text(change.signedPercentage)
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(change == 0 ? Color.secondary : change > 0 ? .positiveGain : .negativeGain)
                        .accessibilityLabel("\(change.signedPercentage) change in range")
                }

                Spacer()
                TimeframePicker(selection: $timeframe)
                    .frame(width: 130)
            }

            if chartData.isEmpty {
                Text(progress == nil ? "Log a weight to start tracking this lift." : "No weights logged in this range.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 110)
            } else {
                ProgressChart(points: chartData, color: color, unit: unit.symbol, selection: $selection)
                    .frame(height: 185)
            }

            if let progress {
                HStack(spacing: 12) {
                    StatValueCard(
                        label: point?.date.formatted(.dateTime.month(.abbreviated).day().year(.twoDigits)) ?? "Last session",
                        value: point?.weight ?? unit.fromLbs(progress.currentWeight),
                        unit: unit.symbol,
                        color: color,
                        showsSelection: point != nil
                    )
                    StatValueCard(
                        label: "Record",
                        value: unit.fromLbs(progress.personalRecord),
                        unit: unit.symbol,
                        color: .brandColor,
                        icon: "trophy.fill"
                    )
                }
            }
        }
        .onChange(of: timeframe, initial: true) { _, _ in refreshChart() }
        .onChange(of: appViewModel.dataRevision) { _, _ in refreshChart() }
    }

    private func refreshChart() {
        selection = nil
        chartData = appViewModel.getExerciseProgressChartData(exerciseId: exerciseId, timeframe: timeframe)
    }
}

private struct StatValueCard: View {
    let label: String
    let value: Double          // already in the display unit
    let unit: String
    let color: Color
    var icon: String? = nil
    var showsSelection = false
    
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
                    .font(.subheadline)
                    .foregroundStyle(showsSelection ? color : .secondary)
                    .lineLimit(1)
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(WeightUnit.formatValue(value))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundColor(.primary)
                Text(unit)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .appCard(cornerRadius: Radius.lg, tint: showsSelection ? color : nil)
        .accessibilityElement(children: .combine)
    }
}
