import SwiftUI
import Charts

// MARK: - Training Load Detail Sheet
struct TrainingLoadDetailSheet: View {
    let data: TrainingLoadData
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // 1. Main Training Load Card
                    TrainingLoadCard(data: data)
                    
                    // 2. Training Load History Chart (Moved up for immediate visual impact)
                    if !data.dailyLoadHistory.isEmpty {
                        TrainingLoadHistoryChart(history: data.dailyLoadHistory)
                    }
                    
                    // 3. Source Breakdown Rings
                    if data.strengthLoadContribution > 0 || data.weeklyWorkouts > 0 {
                        loadSourcesCard
                    }
                    
                    // 4. The Science (ACWR) Card
                    acwrScienceCard
                    
                    // 5. Data & Factors Card
                    dataFactorsCard
                    
                    // 6. Load Levels Guide Card
                    loadLevelsCard
                }
                .padding(20)
            }
            .navigationTitle("Training Load")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
    
    // MARK: - Sub-Cards
    
    private var loadSourcesCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Load Sources")
                .scaledFont(size: 17, weight: .semibold)
                .foregroundColor(.primary)
            
            HStack(spacing: 16) {
                // Strength contribution
                VStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .stroke(Color.brandColor.opacity(0.2), lineWidth: 8)
                            .frame(width: 80, height: 80)
                        
                        Circle()
                            .trim(from: 0, to: data.strengthLoadContribution / 100)
                            .stroke(LinearGradient.brandGradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .frame(width: 80, height: 80)
                            .rotationEffect(.degrees(-90))
                        
                        VStack(spacing: 0) {
                            Image(systemName: "dumbbell.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color.brandColor)
                            Text("\(Int(data.strengthLoadContribution))%")
                                .scaledFont(size: 14, weight: .bold, design: .rounded)
                        }
                    }
                    
                    Text("Strength")
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Cardio contribution
                VStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .stroke(Color.activityGreen.opacity(0.2), lineWidth: 8)
                            .frame(width: 80, height: 80)
                        
                        Circle()
                            .trim(from: 0, to: (100 - data.strengthLoadContribution) / 100)
                            .stroke(Color.activityGreen, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .frame(width: 80, height: 80)
                            .rotationEffect(.degrees(-90))
                        
                        VStack(spacing: 0) {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color.activityGreen)
                            Text("\(Int(100 - data.strengthLoadContribution))%")
                                .scaledFont(size: 14, weight: .bold, design: .rounded)
                        }
                    }
                    
                    Text("Cardio")
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(16)
        .appCard()
    }
    
    private var acwrScienceCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .foregroundColor(.brandColor)
                Text("The Science (ACWR)")
                    .scaledFont(size: 17, weight: .semibold)
            }
            .foregroundColor(.primary)
            
            Text("Training load uses the Acute-to-Chronic Workload Ratio, the gold standard in sports science, to prevent overtraining.")
                .scaledFont(size: 14)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            
            VStack(spacing: 12) {
                insightRow(
                    icon: "bolt.fill", 
                    title: "Current Load", 
                    subtitle: "Total strain from the last 7 days", 
                    value: String(format: "%.1f", data.sevenDayLoad),
                    color: "32D74B"
                )
                insightRow(
                    icon: "calendar.circle.fill", 
                    title: "Baseline", 
                    subtitle: "Average weekly load over the last 28 days", 
                    value: String(format: "%.1f", data.twentyEightDayLoad),
                    color: "32D74B"
                )
                
                // Calculate exact ratio to show the math
                let ratio = data.sevenDayLoad / max(data.twentyEightDayLoad, 1.0)
                insightRow(
                    icon: "arrow.left.and.right", 
                    title: "Trend Ratio", 
                    subtitle: "Compares Current Load against Baseline", 
                    value: String(format: "%.2fx", ratio),
                    color: "32D74B"
                )
            }
        }
        .padding(16)
        .appCard()
    }
    
    private var dataFactorsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "link")
                    .foregroundColor(.brandColor)
                Text("Data Integration")
                    .scaledFont(size: 17, weight: .semibold)
            }
            .foregroundColor(.primary)
            
            Text("Your load is seamlessly calculated by merging two precise data sources:")
                .scaledFont(size: 14)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            
            HStack(spacing: 12) {
                // GrindSheet
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "dumbbell.fill")
                        .font(.system(size: 20))
                        .foregroundColor(Color.brandColor)
                    Text("GrindSheet")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundColor(.primary)
                    Text("Tracks exact weight volume, frequency, and exercise variety.")
                        .scaledFont(size: 12)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(UIColor.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                
                // Apple Watch
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "applewatch")
                        .font(.system(size: 20))
                        .foregroundColor(Color.activityGreen)
                    Text("Apple Watch")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundColor(.primary)
                    Text("Tracks cardio duration, calories burned, and heart rate.")
                        .scaledFont(size: 12)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(UIColor.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            }
        }
        .padding(16)
        .appCard()
    }
    
    private var loadLevelsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Load Levels Guide")
                .scaledFont(size: 17, weight: .semibold)
                .foregroundColor(.primary)
            
            VStack(spacing: 12) {
                loadLevelRow(level: "Very Low", range: "0-20", color: "64748B", description: "Light activity, good for recovery")
                loadLevelRow(level: "Low", range: "20-40", color: "6366F1", description: "Moderate activity level")
                loadLevelRow(level: "Moderate", range: "40-70", color: "A855F7", description: "Balanced training")
                loadLevelRow(level: "High", range: "70-100", color: "F97316", description: "Intense training period")
                loadLevelRow(level: "Very High", range: "100+", color: "DC2626", description: "Consider extra recovery")
            }
        }
        .padding(16)
        .appCard()
    }
    
    // MARK: - Helpers
    
    private func insightRow(icon: String, title: String, subtitle: String, value: String? = nil, color: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: color).opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color(hex: color))
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundColor(.primary)
                Text(subtitle)
                    .scaledFont(size: 13)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            Spacer()
            
            if let value = value {
                Text(value)
                    .scaledFont(size: 16, weight: .bold, design: .rounded)
                    .foregroundColor(.primary)
            }
        }
    }
    
    private func loadLevelRow(level: String, range: String, color: String, description: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: color))
                .frame(width: 4, height: 32)
            
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(level)
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundColor(.primary)
                    Text(range)
                        .scaledFont(size: 13, weight: .medium)
                        .foregroundColor(.secondary)
                }
                Text(description)
                    .scaledFont(size: 13)
                    .foregroundColor(.secondary)
            }
            Spacer()
        }
    }
}

// MARK: - Training Load History Chart
struct TrainingLoadHistoryChart: View {
    let history: [TrainingLoadData.DailyLoad]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Text("Load History")
                    .scaledFont(size: 17, weight: .semibold)
                    .foregroundColor(.primary)
                
                Spacer()
                
                Text("Last 14 days")
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundColor(.secondary)
            }
            
            // Chart
            Chart {
                ForEach(history) { day in
                    // Strength bars
                    BarMark(
                        x: .value("Date", day.date, unit: .day),
                        y: .value("Load", day.strengthLoad)
                    )
                    .foregroundStyle(LinearGradient.brandGradient)
                    .cornerRadius(3)
                    
                    // Cardio bars stacked on top
                    BarMark(
                        x: .value("Date", day.date, unit: .day),
                        y: .value("Load", day.cardioLoad)
                    )
                    .foregroundStyle(Color.activityGreen.gradient)
                    .cornerRadius(3)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 2)) { value in
                    if let date = value.as(Date.self) {
                        AxisValueLabel {
                            Text(date, format: .dateTime.day())
                                .scaledFont(size: 10)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisValueLabel {
                        if let load = value.as(Double.self) {
                            Text("\(Int(load))")
                                .scaledFont(size: 10)
                        }
                    }
                }
            }
            .frame(height: 160)
            
            // Legend
            HStack(spacing: 16) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(LinearGradient.brandGradient)
                        .frame(width: 12, height: 12)
                    Text("Strength")
                        .scaledFont(size: 11, weight: .medium)
                        .foregroundColor(.secondary)
                }
                
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.activityGreen)
                        .frame(width: 12, height: 12)
                    Text("Cardio")
                        .scaledFont(size: 11, weight: .medium)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
        }
        .padding(16)
        .appCard()
    }
}
