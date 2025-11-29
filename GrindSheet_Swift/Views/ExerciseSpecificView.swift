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
    @State private var weight = ""
    @State private var note = ""
    @State private var showSuccess = false
    @State private var animateSuccess = false
    
    private var brandColor: Color {
        categoryColor
    }
    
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
        ZStack {
            ScrollView {
                VStack(spacing: 24) {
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
            .background(
                // Subtle category color gradient at bottom
                LinearGradient(
                    colors: [
                        Color(UIColor.systemBackground),
                        categoryColor.opacity(0.05)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            )
            
            // Success overlay
            if showSuccess {
                successOverlay
            }
        }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showLogSheet) {
            logSheet
        }
    }
    
    // MARK: - Chart Section
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Timeframe Picker
            HStack {
                Text("Progress")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Spacer()
                
                TimeframePicker(selection: $timeframe)
            }
            
            if chartData.isEmpty {
                // Empty state
                VStack(spacing: 16) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary.opacity(0.5))
                    
                    Text("No progress data yet")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    Text("Log your first weight to start tracking progress!")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 200)
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 16)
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
                        .symbolSize(60)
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
                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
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
                .frame(height: 220)
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(UIColor.secondarySystemBackground))
                )
            }
        }
    }
    
    // MARK: - Stats Section
    private var statsSection: some View {
        VStack(spacing: 16) {
            // Current Weight and PR
            HStack(spacing: 24) {
                // Current Weight
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(categoryColor)
                            .frame(width: 8, height: 8)
                        Text("Current")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    
                    Text("\(progress?.currentWeight ?? 0, specifier: "%.0f")")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    
                    Text("lbs")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                
                // Divider
                Rectangle()
                    .fill(Color(UIColor.separator))
                    .frame(width: 1, height: 60)
                
                // Personal Record
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                        Text("Record")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    
                    Text("\(progress?.personalRecord ?? 0, specifier: "%.0f")")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    
                    Text("lbs")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            
            // Progress indicator
            if let gain = timeframeGain {
                Divider()
                
                HStack(spacing: 8) {
                    Image(systemName: gain >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.brandTeal)
                    
                    Text("\(gain >= 0 ? "+" : "")\(gain, specifier: "%.1f")% \(timeframeLabel) progress")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.primary)
                }
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
        )
    }
    
    private var timeframeLabel: String {
        switch timeframe {
        case .twoWeeks: return "2-week"
        case .oneMonth: return "1-month"
        case .all: return "all-time"
        }
    }
    
    // MARK: - Log Button
    private var logButton: some View {
        Button(action: { showLogSheet = true }) {
            Text("Log New Weight")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 30)
                        .fill(categoryColor)
                        .shadow(color: categoryColor.opacity(0.4), radius: 12, x: 0, y: 6)
                )
        }
    }
    
    // MARK: - History Section
    private var historySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Recent History")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
            
            if exerciseLogs.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary.opacity(0.5))
                    
                    Text("No history yet")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    Text("Log your first weight to start tracking progress!")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(32)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(UIColor.secondarySystemBackground))
                )
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(exerciseLogs.prefix(6)) { log in
                        ExerciseLogRow(
                            log: log,
                            categoryColor: categoryColor,
                            onDelete: {
                                Task {
                                    if let userId = authViewModel.user?.id {
                                        await appViewModel.deleteLog(id: log.id, userId: userId)
                                    }
                                }
                            }
                        )
                    }
                }
            }
        }
    }
    
    // MARK: - Log Sheet
    private var logSheet: some View {
        NavigationView {
            VStack(spacing: 24) {
                // Exercise Info
                VStack(spacing: 8) {
                    Text(exercise.name)
                        .font(.title2.bold())
                        .foregroundColor(.primary)
                    
                    if let category = category {
                        Text(category.name)
                            .font(.subheadline)
                            .foregroundColor(categoryColor)
                    }
                }
                .padding(.top, 20)
                
                // Weight Input
                VStack(alignment: .leading, spacing: 12) {
                    Text("Weight")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    HStack(spacing: 12) {
                        TextField("Enter weight", text: $weight)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 24, weight: .bold))
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color(UIColor.tertiarySystemBackground))
                            )
                        
                        Text("lbs")
                            .font(.headline)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 20)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color(UIColor.tertiarySystemBackground))
                            )
                    }
                }
                .padding(.horizontal, 20)
                
                // Note Input
                VStack(alignment: .leading, spacing: 12) {
                    Text("Note (optional)")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    TextEditor(text: $note)
                        .font(.body)
                        .padding(12)
                        .frame(height: 100)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(UIColor.tertiarySystemBackground))
                        )
                        .scrollContentBackground(.hidden)
                }
                .padding(.horizontal, 20)
                
                Spacer()
                
                // Submit Button
                Button(action: submitLog) {
                    HStack(spacing: 12) {
                        if appViewModel.isLoading {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .black))
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                            Text("Log Workout")
                                .font(.headline)
                        }
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(categoryColor)
                            .shadow(color: categoryColor.opacity(0.4), radius: 12, x: 0, y: 6)
                    )
                }
                .disabled(weight.isEmpty || appViewModel.isLoading)
                .opacity(weight.isEmpty ? 0.6 : 1)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .navigationTitle("Log Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showLogSheet = false
                    }
                }
            }
        }
    }
    
    // MARK: - Success Overlay
    private var successOverlay: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
            
            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(categoryColor)
                        .frame(width: 100, height: 100)
                        .scaleEffect(animateSuccess ? 1 : 0.5)
                        .opacity(animateSuccess ? 1 : 0)
                    
                    Image(systemName: "checkmark")
                        .font(.system(size: 50, weight: .bold))
                        .foregroundColor(.black)
                        .scaleEffect(animateSuccess ? 1 : 0)
                }
                
                VStack(spacing: 8) {
                    Text("Workout Logged!")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    
                    Text("\(exercise.name) • \(weight) lbs")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.8))
                }
                .opacity(animateSuccess ? 1 : 0)
                .offset(y: animateSuccess ? 0 : 20)
                
                Button("Done") {
                    withAnimation {
                        showSuccess = false
                        animateSuccess = false
                    }
                }
                .font(.headline)
                .foregroundColor(.black)
                .padding(.horizontal, 40)
                .padding(.vertical, 14)
                .background(categoryColor)
                .cornerRadius(12)
                .opacity(animateSuccess ? 1 : 0)
            }
            .padding(40)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                animateSuccess = true
            }
        }
    }
    
    // MARK: - Submit Logic
    func submitLog() {
        guard let user = authViewModel.user,
              let weightVal = Double(weight) else { return }
        
        Task {
            await appViewModel.addLog(
                userId: user.id,
                exerciseId: exercise.id,
                weight: weightVal,
                note: note.isEmpty ? nil : note,
                weightUnit: "lbs"
            )
            
            // Close sheet and show success
            showLogSheet = false
            withAnimation {
                showSuccess = true
            }
            
            // Reset form after delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                weight = ""
                note = ""
            }
        }
    }
}

// MARK: - Exercise Log Row
struct ExerciseLogRow: View {
    let log: ExerciseLog
    let categoryColor: Color
    let onDelete: () -> Void
    
    var body: some View {
        HStack(spacing: 16) {
            // Date indicator
            VStack(spacing: 2) {
                Text(log.timestamp, format: .dateTime.day())
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text(log.timestamp, format: .dateTime.month(.abbreviated))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .frame(width: 50)
            
            // Divider
            Rectangle()
                .fill(categoryColor)
                .frame(width: 3)
                .clipShape(Capsule())
            
            // Details
            VStack(alignment: .leading, spacing: 4) {
                Text("\(log.weight, specifier: "%.0f") lbs")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                if let note = log.note, !note.isEmpty {
                    Text(note)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                
                Text(log.timestamp, format: .dateTime.hour().minute())
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Delete button
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 16))
                    .foregroundColor(.red.opacity(0.7))
                    .padding(8)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(UIColor.secondarySystemBackground))
        )
    }
}
