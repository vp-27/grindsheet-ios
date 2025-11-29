import SwiftUI

// MARK: - Glass Card View
struct GlassCard<Content: View>: View {
    let content: Content
    var cornerRadius: CGFloat = 20
    var padding: CGFloat = 16
    
    init(cornerRadius: CGFloat = 20, padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }
    
    var body: some View {
        content
            .padding(padding)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.glassBorder, lineWidth: 0.5)
            )
    }
}

// MARK: - Category Badge
struct CategoryBadge: View {
    let name: String
    let color: Color
    var size: Size = .medium
    
    enum Size {
        case small, medium, large
        
        var fontSize: CGFloat {
            switch self {
            case .small: return 10
            case .medium: return 12
            case .large: return 14
            }
        }
        
        var padding: EdgeInsets {
            switch self {
            case .small: return EdgeInsets(top: 3, leading: 6, bottom: 3, trailing: 6)
            case .medium: return EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10)
            case .large: return EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)
            }
        }
    }
    
    var body: some View {
        Text(name)
            .font(.system(size: size.fontSize, weight: .semibold))
            .foregroundColor(color)
            .padding(size.padding)
            .background(color.opacity(0.15))
            .clipShape(Capsule())
    }
}

// MARK: - Exercise Card
struct ExerciseCard: View {
    let exerciseName: String
    let weight: Double
    let categoryColor: Color
    let percentGain: Double?
    let isPR: Bool
    let timestamp: Date?
    let miniChartData: [Double]?
    
    @Environment(\.colorScheme) var colorScheme
    
    init(
        exerciseName: String,
        weight: Double,
        categoryColor: Color,
        percentGain: Double? = nil,
        isPR: Bool = false,
        timestamp: Date? = nil,
        miniChartData: [Double]? = nil
    ) {
        self.exerciseName = exerciseName
        self.weight = weight
        self.categoryColor = categoryColor
        self.percentGain = percentGain
        self.isPR = isPR
        self.timestamp = timestamp
        self.miniChartData = miniChartData
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top: Exercise name + Time/Arrow
            HStack(alignment: .top) {
                Text(exerciseName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(categoryColor)
                    .lineLimit(2)
                
                Spacer()
                
                HStack(spacing: 4) {
                    if let timestamp = timestamp {
                        Text(timestamp.isToday ? timestamp.formattedTime() : timestamp.formattedRelative())
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary.opacity(0.6))
                }
            }
            
            // Mini Chart (if data available)
            if let chartData = miniChartData, chartData.count > 1 {
                MiniProgressChart(data: chartData, color: categoryColor)
                    .frame(height: 40)
            }
            
            // Bottom: Weight + Stats
            HStack(alignment: .bottom) {
                // Weight
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(weight.formatted())
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    Text("lbs")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 4) {
                    if isPR {
                        Text("PR")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color(hex: "f59e0b"), Color(hex: "ea580c")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    }
                    
                    if let gain = percentGain, gain != 0 {
                        HStack(spacing: 2) {
                            Image(systemName: gain > 0 ? "arrow.up.right" : "arrow.down.right")
                                .font(.system(size: 10, weight: .semibold))
                            Text("\(abs(gain).formatted())%")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundColor(gain > 0 ? .positiveGain : .negativeGain)
                    } else if miniChartData == nil || miniChartData?.count == 1 {
                        Text("First log")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [categoryColor.opacity(0.08), categoryColor.opacity(0.02)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(categoryColor.opacity(0.15), lineWidth: 1)
        )
    }
}

// MARK: - Mini Progress Chart
struct MiniProgressChart: View {
    let data: [Double]
    let color: Color
    
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            
            let minVal = data.min() ?? 0
            let maxVal = data.max() ?? 1
            let range = maxVal - minVal > 0 ? maxVal - minVal : 1
            
            Path { path in
                let points = data.enumerated().map { (index, value) -> CGPoint in
                    let x = width * CGFloat(index) / CGFloat(max(1, data.count - 1))
                    let y = height - (height * 0.8) * CGFloat((value - minVal) / range) - height * 0.1
                    return CGPoint(x: x, y: y)
                }
                
                guard let first = points.first else { return }
                path.move(to: first)
                
                for point in points.dropFirst() {
                    path.addLine(to: point)
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            
            // Gradient fill
            Path { path in
                let points = data.enumerated().map { (index, value) -> CGPoint in
                    let x = width * CGFloat(index) / CGFloat(max(1, data.count - 1))
                    let y = height - (height * 0.8) * CGFloat((value - minVal) / range) - height * 0.1
                    return CGPoint(x: x, y: y)
                }
                
                guard let first = points.first else { return }
                path.move(to: CGPoint(x: first.x, y: height))
                path.addLine(to: first)
                
                for point in points.dropFirst() {
                    path.addLine(to: point)
                }
                
                if let last = points.last {
                    path.addLine(to: CGPoint(x: last.x, y: height))
                }
                path.closeSubpath()
            }
            .fill(
                LinearGradient(
                    colors: [color.opacity(0.25), color.opacity(0.02)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }
}

// MARK: - Streak Badge
struct StreakBadge: View {
    let streak: Int
    let hasLoggedToday: Bool
    
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "flame.fill")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(
                    streak > 0 && hasLoggedToday ?
                    LinearGradient(colors: [.orange, .red], startPoint: .bottom, endPoint: .top) :
                    LinearGradient(colors: [.gray, .gray], startPoint: .bottom, endPoint: .top)
                )
                .shadow(color: streak > 0 && hasLoggedToday ? .orange.opacity(0.5) : .clear, radius: 4)
            
            Text("\(streak)")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(streak > 0 && hasLoggedToday ? .orange : .secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(Color(UIColor.tertiarySystemBackground))
        )
    }
}

// MARK: - Category Filter Chip
struct CategoryFilterChip: View {
    let title: String
    let isSelected: Bool
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(isSelected ? .white : color)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    Capsule()
                        .fill(isSelected ? color : color.opacity(0.12))
                )
                .animation(.spring(response: 0.3), value: isSelected)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Weekly Category Circle
struct WeeklyCircle: View {
    let categoryName: String
    let color: Color
    let isCompleted: Bool
    let hasWarning: Bool
    
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.3), lineWidth: 3)
                    .frame(width: 44, height: 44)
                
                if hasWarning && !isCompleted {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.orange)
                } else if isCompleted {
                    Circle()
                        .fill(color)
                        .frame(width: 44, height: 44)
                    
                    Image(systemName: "checkmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            
            Text(categoryName)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }
}

// MARK: - Empty State View
struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var action: (() -> Void)? = nil
    var actionTitle: String? = nil
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 50))
                .foregroundColor(.secondary.opacity(0.5))
            
            Text(title)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.primary)
            
            Text(message)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            if let action = action, let actionTitle = actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.brandTeal)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - Segmented Timeframe Picker
struct TimeframePicker: View {
    @Binding var selection: AppViewModel.Timeframe
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppViewModel.Timeframe.allCases, id: \.self) { timeframe in
                Button(action: {
                    withAnimation(.spring(response: 0.3)) {
                        selection = timeframe
                    }
                }) {
                    Text(timeframe.rawValue)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(selection == timeframe ? .white : .secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(selection == timeframe ? Color.brandTeal : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color(UIColor.tertiarySystemBackground))
        .clipShape(Capsule())
    }
}

// MARK: - Activity Log Row
struct ActivityLogRow: View {
    let exerciseName: String
    let weight: Double
    let timestamp: Date
    let categoryColor: Color
    let note: String?
    
    var body: some View {
        HStack(spacing: 12) {
            // Category indicator
            Circle()
                .fill(categoryColor)
                .frame(width: 8, height: 8)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(exerciseName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.primary)
                
                HStack(spacing: 8) {
                    Text(timestamp.formattedRelative())
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    
                    if let note = note, !note.isEmpty {
                        Text("•")
                            .foregroundColor(.secondary)
                        Text(note)
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            
            Spacer()
            
            Text("\(weight.formatted()) lbs")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(.brandTeal)
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - PR Card
struct PRCard: View {
    let exerciseName: String
    let weight: Double
    let date: Date
    let rank: Int?
    
    var body: some View {
        HStack(spacing: 14) {
            if let rank = rank {
                ZStack {
                    Circle()
                        .fill(rankColor.opacity(0.15))
                        .frame(width: 36, height: 36)
                    
                    if rank <= 3 {
                        Image(systemName: rank == 1 ? "trophy.fill" : "medal.fill")
                            .font(.system(size: 16))
                            .foregroundColor(rankColor)
                    } else {
                        Text("#\(rank)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(rankColor)
                    }
                }
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(exerciseName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text(date.formattedRelative())
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Text("\(weight.formatted()) lbs")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(.brandTeal)
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    
    private var rankColor: Color {
        switch rank {
        case 1: return .yellow
        case 2: return Color(hex: "C0C0C0") // Silver
        case 3: return Color(hex: "CD7F32") // Bronze
        default: return .secondary
        }
    }
}

// MARK: - Section Header
struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var action: (() -> Void)? = nil
    var actionTitle: String? = nil
    
    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.primary)
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            if let action = action, let actionTitle = actionTitle {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(actionTitle)
                            .font(.system(size: 14, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(.brandTeal)
                }
            }
        }
    }
}

// MARK: - Floating Action Button
struct FloatingAddButton: View {
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color.brandTeal)
                    .frame(width: 60, height: 60)
                    .shadow(color: Color.brandTeal.opacity(0.4), radius: 12, x: 0, y: 6)
                
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.black)
            }
        }
    }
}

// MARK: - Search Bar
struct SearchBar: View {
    @Binding var text: String
    var placeholder: String = "Search..."
    
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16))
                .foregroundColor(.secondary)
            
            TextField(placeholder, text: $text)
                .font(.system(size: 16))
            
            if !text.isEmpty {
                Button(action: { text = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(12)
        .background(Color(UIColor.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
