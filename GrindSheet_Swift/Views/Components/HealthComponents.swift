import SwiftUI

// MARK: - Activity Rings View
struct ActivityRingsView: View {
    let data: ActivityRingsData
    var size: CGFloat = 120
    var lineWidth: CGFloat = 12
    var showLabels: Bool = true
    
    var body: some View {
        ZStack {
            // Move ring (outermost, red/pink)
            RingView(
                progress: data.moveProgress,
                color: Color(hex: "FF2D55"),
                size: size,
                lineWidth: lineWidth
            )
            
            // Exercise ring (middle, green)
            RingView(
                progress: data.exerciseProgress,
                color: Color(hex: "34C759"),
                size: size - (lineWidth * 2 + 4),
                lineWidth: lineWidth
            )
            
            // Stand ring (innermost, blue/teal)
            RingView(
                progress: data.standProgress,
                color: Color(hex: "00C7BE"),
                size: size - (lineWidth * 4 + 8),
                lineWidth: lineWidth
            )
            
            // Center content
            if showLabels {
                VStack(spacing: 2) {
                    Text("\(Int(data.moveCalories))")
                        .font(.system(size: size * 0.15, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    Text("CAL")
                        .font(.system(size: size * 0.08, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

// MARK: - Ring View
struct RingView: View {
    let progress: Double
    let color: Color
    let size: CGFloat
    let lineWidth: CGFloat
    
    var body: some View {
        ZStack {
            // Background ring
            Circle()
                .stroke(color.opacity(0.2), lineWidth: lineWidth)
                .frame(width: size, height: size)
            
            // Progress ring
            Circle()
                .trim(from: 0, to: min(progress, 1.0))
                .stroke(
                    color,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .frame(width: size, height: size)
                .rotationEffect(.degrees(-90))
            
            // Overflow ring (for > 100%)
            if progress > 1.0 {
                Circle()
                    .trim(from: 0, to: min(progress - 1.0, 1.0))
                    .stroke(
                        color.opacity(0.7),
                        style: StrokeStyle(lineWidth: lineWidth * 0.7, lineCap: .round)
                    )
                    .frame(width: size, height: size)
                    .rotationEffect(.degrees(-90))
            }
        }
    }
}

// MARK: - Compact Activity Rings (for cards)
struct CompactActivityRingsView: View {
    let data: ActivityRingsData
    
    var body: some View {
        HStack(spacing: 16) {
            // Move
            RingMetric(
                icon: "flame.fill",
                value: "\(Int(data.moveCalories))",
                unit: "kcal",
                progress: data.moveProgress,
                color: Color(hex: "FF2D55")
            )
            
            // Exercise
            RingMetric(
                icon: "figure.run",
                value: "\(Int(data.exerciseMinutes))",
                unit: "min",
                progress: data.exerciseProgress,
                color: Color(hex: "34C759")
            )
            
            // Stand
            RingMetric(
                icon: "figure.stand",
                value: "\(Int(data.standHours))",
                unit: "hrs",
                progress: data.standProgress,
                color: Color(hex: "00C7BE")
            )
        }
    }
}

struct RingMetric: View {
    let icon: String
    let value: String
    let unit: String
    let progress: Double
    let color: Color
    
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.2), lineWidth: 4)
                    .frame(width: 44, height: 44)
                
                Circle()
                    .trim(from: 0, to: min(progress, 1.0))
                    .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 44, height: 44)
                    .rotationEffect(.degrees(-90))
                
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(color)
            }
            
            VStack(spacing: 0) {
                Text(value)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text(unit)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - Health Metric Card
struct HealthMetricCard: View {
    let type: HealthMetricType
    let value: Double
    let subtitle: String?
    
    @Environment(\.colorScheme) var colorScheme
    
    init(type: HealthMetricType, value: Double, subtitle: String? = nil) {
        self.type = type
        self.value = value
        self.subtitle = subtitle
    }
    
    var formattedValue: String {
        switch type {
        case .activeCalories, .steps:
            return value >= 1000 ? String(format: "%.1fk", value / 1000) : "\(Int(value))"
        case .exerciseTime:
            return "\(Int(value))"
        case .heartRate:
            return "\(Int(value))"
        case .sleep:
            let hours = Int(value)
            let minutes = Int((value - Double(hours)) * 60)
            return "\(hours)h \(minutes)m"
        case .distance:
            return String(format: "%.1f", value)
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Icon and title
            HStack(spacing: 6) {
                Image(systemName: type.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: type.color))
                
                Text(type.rawValue)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                
                Spacer()
            }
            
            // Value
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(formattedValue)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                if type != .sleep {
                    Text(type.unit)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
            
            // Subtitle
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color(hex: type.color).opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - Training Load Card
struct TrainingLoadCard: View {
    let data: TrainingLoadData
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: data.loadLevel.color))
                
                Text("Training Load")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.primary)
                
                Spacer()
                
                // Trend indicator
                HStack(spacing: 3) {
                    Image(systemName: data.trend.icon)
                        .font(.system(size: 10, weight: .bold))
                    Text(data.trend.rawValue)
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundColor(trendColor)
            }
            
            // Load value and level
            HStack(alignment: .bottom, spacing: 8) {
                Text("\(Int(data.currentLoad))")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.loadLevel.rawValue)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color(hex: data.loadLevel.color))
                    Text("This Week")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Source breakdown pill
                if data.strengthLoadContribution > 0 || data.weeklyWorkouts > 0 {
                    HStack(spacing: 4) {
                        if data.strengthLoadContribution > 0 {
                            Image(systemName: "dumbbell.fill")
                                .font(.system(size: 9, weight: .bold))
                            Text("\(Int(data.strengthLoadContribution))%")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        if data.strengthLoadContribution > 0 && data.weeklyWorkouts > 0 {
                            Text("•")
                                .font(.system(size: 8))
                                .foregroundColor(.secondary)
                        }
                        if data.weeklyWorkouts > 0 {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 9, weight: .bold))
                            Text("\(Int(100 - data.strengthLoadContribution))%")
                                .font(.system(size: 10, weight: .semibold))
                        }
                    }
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color(UIColor.tertiarySystemFill))
                    )
                }
            }
            
            // Load bar with segmented colors showing contribution
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    // Background
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(UIColor.tertiarySystemFill))
                    
                    // Combined fill with gradient
                    HStack(spacing: 0) {
                        // Strength portion (orange/red)
                        if data.strengthLoadContribution > 0 {
                            let strengthWidth = geo.size.width * min(data.currentLoad / 100, 1.0) * (data.strengthLoadContribution / 100)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: "FF9500"), Color(hex: "FF6B00")],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: strengthWidth)
                        }
                        
                        // Cardio/HealthKit portion (green/teal)
                        if data.weeklyWorkouts > 0 {
                            let cardioWidth = geo.size.width * min(data.currentLoad / 100, 1.0) * ((100 - data.strengthLoadContribution) / 100)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: "34C759"), Color(hex: "00C7BE")],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: cardioWidth)
                        }
                        
                        // If only strength (no HealthKit), show full bar
                        if data.weeklyWorkouts == 0 && data.strengthLoadContribution > 0 {
                            // Bar already shown above
                        }
                        
                        // If only HealthKit (no strength logs), show original gradient
                        if data.strengthLoadContribution == 0 && data.weeklyWorkouts > 0 {
                            // Already covered above
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            .frame(height: 8)
            
            // Stats rows - Strength Training (from GrindSheet + Watch)
            if data.strengthSessions > 0 || data.exercisesLogged > 0 || data.strengthMinutes > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    // Section header
                    HStack(spacing: 4) {
                        Image(systemName: "dumbbell.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text("STRENGTH")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundColor(Color(hex: "FF9500"))
                    
                    HStack(spacing: 0) {
                        StatItemCompact(value: "\(data.strengthSessions)", label: "Sessions")
                        Spacer()
                        StatItemCompact(value: formatVolume(data.totalVolume), label: "Volume")
                        Spacer()
                        StatItemCompact(value: "\(Int(data.strengthMinutes))", label: "Min")
                        Spacer()
                        StatItemCompact(value: "\(Int(data.strengthCalories))", label: "Cal")
                    }
                }
            }
            
            // Stats rows - Cardio (from HealthKit) - only show if there are cardio workouts
            if data.weeklyWorkouts > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    // Section header
                    HStack(spacing: 4) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text("CARDIO")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundColor(Color(hex: "34C759"))
                    
                    HStack(spacing: 0) {
                        StatItemCompact(value: "\(data.weeklyWorkouts)", label: "Workouts")
                        Spacer()
                        StatItemCompact(value: "\(Int(data.weeklyMinutes - data.strengthMinutes))", label: "Min")
                        Spacer()
                        StatItemCompact(value: "\(Int(data.weeklyCalories - data.strengthCalories))", label: "Cal")
                        Spacer()
                        Color.clear.frame(width: 50) // Balance the layout
                    }
                }
            }
            
            // If no data at all, show empty state hint
            if data.strengthSessions == 0 && data.weeklyWorkouts == 0 && data.strengthMinutes == 0 {
                HStack(spacing: 0) {
                    StatItem(value: "0", label: "Sessions")
                    Spacer()
                    StatItem(value: "0", label: "Exercises")
                    Spacer()
                    StatItem(value: "0", label: "Volume")
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
        )
    }
    
    private var trendColor: Color {
        switch data.trend {
        case .increasing: return Color(hex: "34C759")
        case .steady: return .secondary
        case .decreasing: return Color(hex: "FF9500")
        }
    }
    
    private var loadGradientColors: [Color] {
        [
            Color(hex: "4A90D9"),
            Color(hex: "34C759"),
            Color(hex: "FFD60A"),
            Color(hex: "FF9500"),
            Color(hex: "FF3B30")
        ]
    }
    
    private func formatVolume(_ volume: Double) -> String {
        if volume >= 1000 {
            return String(format: "%.1fk", volume / 1000)
        }
        return "\(Int(volume))"
    }
}

// MARK: - Stat Item with Icon
struct StatItemWithIcon: View {
    let icon: String
    let value: String
    let label: String
    var color: Color = .primary
    
    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(color.opacity(0.8))
                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
            }
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.secondary)
        }
    }
}

struct StatItem: View {
    let value: String
    let label: String
    
    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.secondary)
        }
    }
}

// Compact stat item for tighter layouts (4 items in a row)
struct StatItemCompact: View {
    let value: String
    let label: String
    
    var body: some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(minWidth: 50)
    }
}

// MARK: - Activity Rings Card (Full Card Version)
struct ActivityRingsCard: View {
    let data: ActivityRingsData
    
    var body: some View {
        HStack(spacing: 20) {
            // Rings
            ActivityRingsView(data: data, size: 100, lineWidth: 10, showLabels: false)
            
            // Stats
            VStack(alignment: .leading, spacing: 12) {
                RingStatRow(
                    icon: "flame.fill",
                    color: Color(hex: "FF2D55"),
                    title: "Move",
                    value: "\(Int(data.moveCalories))/\(Int(data.moveGoal))",
                    unit: "kcal"
                )
                
                RingStatRow(
                    icon: "figure.run",
                    color: Color(hex: "34C759"),
                    title: "Exercise",
                    value: "\(Int(data.exerciseMinutes))/\(Int(data.exerciseGoal))",
                    unit: "min"
                )
                
                RingStatRow(
                    icon: "figure.stand",
                    color: Color(hex: "00C7BE"),
                    title: "Stand",
                    value: "\(Int(data.standHours))/\(Int(data.standGoal))",
                    unit: "hrs"
                )
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
        )
    }
}

struct RingStatRow: View {
    let icon: String
    let color: Color
    let title: String
    let value: String
    let unit: String
    
    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
                .frame(width: 50, alignment: .leading)
            
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            
            Text(unit)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - Workout Row
struct WorkoutRow: View {
    let workout: WorkoutSummary
    
    var body: some View {
        HStack(spacing: 12) {
            // Icon
            ZStack {
                Circle()
                    .fill(Color(hex: "34C759").opacity(0.15))
                    .frame(width: 40, height: 40)
                
                Image(systemName: workout.activityIcon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color(hex: "34C759"))
            }
            
            // Info
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.activityName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text(workout.startDate, format: .dateTime.hour().minute())
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Stats
            VStack(alignment: .trailing, spacing: 2) {
                Text(workout.durationFormatted)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text("\(Int(workout.calories)) kcal")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
        )
    }
}

// MARK: - Health Connect Prompt
struct HealthConnectPrompt: View {
    let onConnect: () -> Void
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "heart.text.square.fill")
                .font(.system(size: 40))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(hex: "FF2D55"), Color(hex: "FF6B6B")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            
            VStack(spacing: 6) {
                Text("Connect Apple Health")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text("See your activity, workouts, and health metrics all in one place")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Button(action: onConnect) {
                Text("Connect")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "FF2D55"), Color(hex: "FF6B6B")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(Capsule())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
        )
    }
}

// MARK: - Previews
#Preview("Activity Rings") {
    VStack(spacing: 20) {
        ActivityRingsView(
            data: ActivityRingsData(
                moveCalories: 420,
                moveGoal: 500,
                exerciseMinutes: 25,
                exerciseGoal: 30,
                standHours: 8,
                standGoal: 12
            )
        )
        
        ActivityRingsCard(
            data: ActivityRingsData(
                moveCalories: 420,
                moveGoal: 500,
                exerciseMinutes: 25,
                exerciseGoal: 30,
                standHours: 8,
                standGoal: 12
            )
        )
        .padding()
    }
    .padding()
}

#Preview("Health Cards") {
    VStack(spacing: 12) {
        HStack(spacing: 12) {
            HealthMetricCard(type: .activeCalories, value: 847, subtitle: "Goal: 500")
            HealthMetricCard(type: .heartRate, value: 72, subtitle: "Resting: 58")
        }
        
        HStack(spacing: 12) {
            HealthMetricCard(type: .steps, value: 8234)
            HealthMetricCard(type: .sleep, value: 7.38)
        }
        
        TrainingLoadCard(data: TrainingLoadData(
            currentLoad: 62,
            trend: .increasing,
            weeklyWorkouts: 3,
            weeklyMinutes: 245,
            weeklyCalories: 1840,
            sevenDayLoad: 310,
            twentyEightDayLoad: 280,
            strengthSessions: 4,
            totalVolume: 24500,
            exercisesLogged: 18,
            strengthLoadContribution: 65,
            strengthMinutes: 145,
            strengthCalories: 920,
            dailyLoadHistory: []
        ))
    }
    .padding()
}
