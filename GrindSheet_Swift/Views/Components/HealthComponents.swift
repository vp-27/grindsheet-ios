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
                color: Color.ringMove,
                size: size,
                lineWidth: lineWidth
            )
            
            // Exercise ring (middle, green)
            RingView(
                progress: data.exerciseProgress,
                color: Color.activityGreen,
                size: size - (lineWidth * 2 + 4),
                lineWidth: lineWidth
            )
            
            // Stand ring (innermost, blue/teal)
            RingView(
                progress: data.standProgress,
                color: Color.ringStand,
                size: size - (lineWidth * 4 + 8),
                lineWidth: lineWidth
            )
            
            // Center content
            if showLabels {
                VStack(spacing: 2) {
                    Text("\(Int(data.moveCalories))")
                        .scaledFont(size: size * 0.15, weight: .bold, design: .rounded)
                        .foregroundColor(.primary)
                    Text("CAL")
                        .scaledFont(size: size * 0.08, weight: .medium)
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

// MARK: - Training Load Card
struct TrainingLoadCard: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    let data: TrainingLoadData
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: data.loadLevel.color))
                
                Text("Training Load")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundColor(.primary)
                
                Spacer()
                
                // Trend indicator
                HStack(spacing: 3) {
                    Image(systemName: data.trend.icon)
                        .font(.system(size: 10, weight: .bold))
                    Text(data.trend.rawValue)
                        .scaledFont(size: 11, weight: .medium)
                }
                .foregroundColor(trendColor)
            }
            
            // Load value and level
            HStack(alignment: .bottom, spacing: 8) {
                Text("\(Int(data.currentLoad))")
                    .scaledFont(size: 36, weight: .bold, design: .rounded)
                    .foregroundColor(.primary)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.loadLevel.rawValue)
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundColor(Color(hex: data.loadLevel.color))
                    Text("This Week")
                        .scaledFont(size: 11)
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
                                .scaledFont(size: 10, weight: .semibold)
                        }
                        if data.strengthLoadContribution > 0 && data.weeklyWorkouts > 0 {
                            Text("•")
                                .scaledFont(size: 8)
                                .foregroundColor(.secondary)
                        }
                        if data.weeklyWorkouts > 0 {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 9, weight: .bold))
                            Text("\(Int(100 - data.strengthLoadContribution))%")
                                .scaledFont(size: 10, weight: .semibold)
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
                                        colors: [Color.activityGreen, Color.ringStand],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: cardioWidth)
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
                            .scaledFont(size: 9, weight: .bold)
                    }
                    .foregroundColor(Color(hex: "FF9500"))
                    
                    HStack(spacing: 0) {
                        StatItemCompact(value: "\(data.strengthSessions)", label: "Sessions")
                        Spacer()
                        StatItemCompact(value: formatVolume(appViewModel.weightUnit.fromLbs(data.totalVolume)), label: "Volume (\(appViewModel.weightUnit.symbol))")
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
                            .scaledFont(size: 9, weight: .bold)
                    }
                    .foregroundColor(Color.activityGreen)
                    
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
        .appCard()
    }
    
    private var trendColor: Color {
        switch data.trend {
        case .increasing: return Color.activityGreen
        case .steady: return .secondary
        case .decreasing: return Color(hex: "FF9500")
        }
    }
    
    private func formatVolume(_ volume: Double) -> String {
        if volume >= 1000 {
            return String(format: "%.1fk", volume / 1000)
        }
        return "\(Int(volume))"
    }
}

struct StatItem: View {
    let value: String
    let label: String
    
    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .scaledFont(size: 16, weight: .bold, design: .rounded)
                .foregroundColor(.primary)
            Text(label)
                .scaledFont(size: 10, weight: .medium)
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
                .scaledFont(size: 14, weight: .bold, design: .rounded)
                .foregroundColor(.primary)
            Text(label)
                .scaledFont(size: 9, weight: .medium)
                .foregroundColor(.secondary)
        }
        .frame(minWidth: 50)
    }
}

// MARK: - Previews
#Preview("Activity Rings") {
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
    .padding()
}

#Preview("Training Load") {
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
    .padding()
    .environmentObject(AppViewModel())
}
