import SwiftUI

// MARK: - Preference Key for Scroll Offset
private struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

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

// MARK: - Exercise Card (Apple Health Style - Horizontal Row)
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
        VStack(alignment: .leading, spacing: 8) {
            // Top row: Exercise name + PR badge + chevron
            HStack(alignment: .center, spacing: 6) {
                Text(exerciseName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(categoryColor)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                
                if isPR {
                    Text("PR")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "f59e0b"), Color(hex: "ea580c")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .clipShape(Capsule())
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary.opacity(0.5))
            }
            
            // Bottom row: Weight + percent on left, chart on right
            HStack(alignment: .center, spacing: 16) {
                // Weight and percent gain
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(weight.formatted())
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    Text("lbs")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    if let gain = percentGain, gain != 0 {
                        HStack(spacing: 2) {
                            Image(systemName: gain > 0 ? "arrow.up.right" : "arrow.down.right")
                                .font(.system(size: 9, weight: .semibold))
                            Text("\(abs(gain).formatted())%")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(gain > 0 ? .positiveGain : .negativeGain)
                        .padding(.leading, 4)
                    }
                }
                
                Spacer()
                
                // Mini Chart on right
                if let chartData = miniChartData, chartData.count > 1 {
                    MiniProgressChart(data: chartData, color: categoryColor)
                        .frame(width: 90, height: 36)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(UIColor.secondarySystemBackground))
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
                .fill(.ultraThinMaterial)
        )
        .overlay(
            Capsule()
                .strokeBorder(Color(UIColor.separator).opacity(0.3), lineWidth: 0.5)
        )
    }
}

// MARK: - Category Filter Chip (Legacy - use ScrollableSegmentPicker for new implementations)
struct CategoryFilterChip: View {
    let title: String
    let isSelected: Bool
    let color: Color
    let action: () -> Void
    
    @Environment(\.colorScheme) var colorScheme
    
    // Determine text color when selected
    private var selectedTextColor: Color {
        // For primary color (used by "All" button), use appropriate contrast
        if color == .primary {
            return colorScheme == .dark ? .black : .white
        }
        return .white
    }
    
    // Determine text color when not selected
    private var unselectedTextColor: Color {
        if color == .primary {
            return .primary
        }
        return color
    }
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(isSelected ? selectedTextColor : unselectedTextColor)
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

// MARK: - Scrollable Segment Picker (iOS 26 Native Style with Colors)
/// A horizontally scrollable segmented picker that mimics iOS 26 native style
/// but supports individual colors per segment and more items than a standard segmented control
struct ScrollableSegmentPicker<T: Hashable>: View {
    let items: [SegmentItem<T>]
    @Binding var selection: T?
    var showAllOption: Bool = false
    var allOptionTitle: String = "All"
    var showBackground: Bool = true  // Set to false when used inside Forms
    
    @Environment(\.colorScheme) var colorScheme
    @Namespace private var animation
    @State private var contentSize: CGSize = .zero
    @State private var scrollViewSize: CGSize = .zero
    @State private var scrollOffset: CGFloat = 0
    
    struct SegmentItem<T: Hashable>: Identifiable {
        let id: T
        let title: String
        let color: Color
        
        init(id: T, title: String, color: Color = .primary) {
            self.id = id
            self.title = title
            self.color = color
        }
    }
    
    private var selectedColor: Color {
        if selection == nil {
            return colorScheme == .dark ? .white : .black
        }
        return items.first { $0.id == selection }?.color ?? .primary
    }
    
    // Check if content is scrollable and if we're not at the end
    private var showRightFade: Bool {
        let maxOffset = contentSize.width - scrollViewSize.width
        return contentSize.width > scrollViewSize.width && scrollOffset < maxOffset - 10
    }
    
    // Check if we're not at the start
    private var showLeftFade: Bool {
        return scrollOffset > 10
    }
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    // "All" option if enabled
                    if showAllOption {
                        segmentButton(
                            id: nil,
                            title: allOptionTitle,
                            color: colorScheme == .dark ? .white : .black,
                            isSelected: selection == nil
                        )
                        .id("all")
                    }
                    
                    // Individual segments
                    ForEach(items) { item in
                        segmentButton(
                            id: item.id,
                            title: item.title,
                            color: item.color,
                            isSelected: selection == item.id
                        )
                        .id(item.id)
                    }
                }
                .padding(.horizontal, showBackground ? 5 : 0)
                .padding(.vertical, showBackground ? 5 : 0)
                .background(
                    GeometryReader { geo in
                        Group {
                            if showBackground {
                                Capsule()
                                    .fill(Color(UIColor.secondarySystemBackground))
                            } else {
                                Color.clear
                            }
                        }
                        .onAppear {
                            contentSize = geo.size
                        }
                        .onChange(of: geo.size) { _, newSize in
                            contentSize = newSize
                        }
                        .preference(key: ScrollOffsetPreferenceKey.self, value: geo.frame(in: .named("scrollView")).minX)
                    }
                )
            }
            .coordinateSpace(name: "scrollView")
            .onPreferenceChange(ScrollOffsetPreferenceKey.self) { value in
                scrollOffset = -value
            }
            .background(
                GeometryReader { geo in
                    Color.clear.onAppear {
                        scrollViewSize = geo.size
                    }
                    .onChange(of: geo.size) { _, newSize in
                        scrollViewSize = newSize
                    }
                }
            )
            .onChange(of: selection) { _, newValue in
                withAnimation(.smooth(duration: 0.4, extraBounce: 0.08)) {
                    if let newValue = newValue {
                        proxy.scrollTo(newValue, anchor: .center)
                    } else if showAllOption {
                        proxy.scrollTo("all", anchor: .center)
                    }
                }
            }
        }
    }
    
    private func segmentButton(id: T?, title: String, color: Color, isSelected: Bool) -> some View {
        Button {
            // Enhanced haptic feedback based on selection state
            let haptic = UIImpactFeedbackGenerator(style: isSelected ? .light : .medium)
            haptic.impactOccurred()
            
            // Subtle selection confirmation haptic
            if !isSelected {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    let selectionHaptic = UISelectionFeedbackGenerator()
                    selectionHaptic.selectionChanged()
                }
            }
            
            withAnimation(.smooth(duration: 0.4, extraBounce: 0.08)) {
                selection = id
            }
        } label: {
            Text(title)
                .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .rounded))
                .foregroundColor(isSelected ? selectedTextColor(for: color) : color.opacity(0.9))
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .contentShape(Capsule())
                .background {
                    if isSelected {
                        Capsule()
                            .fill(color.gradient)
                            .matchedGeometryEffect(id: "selectedSegment", in: animation)
                            .overlay(
                                Capsule()
                                    .strokeBorder(color.opacity(0.2), lineWidth: 0.5)
                                    .blendMode(.plusLighter)
                            )
                    } else {
                        Capsule()
                            .fill(.ultraThinMaterial)
                            .overlay(
                                Capsule()
                                    .strokeBorder(color.opacity(0.15), lineWidth: 0.5)
                            )
                    }
                }
        }
        .buttonStyle(ScaleButtonStyle(scale: 0.96))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
    
    private func selectedTextColor(for color: Color) -> Color {
        // For light colors, use dark text; for dark colors, use white
        if color == .primary || color == .white {
            return colorScheme == .dark ? .black : .white
        }
        return .white
    }
}

// MARK: - Compact Category Picker (For Forms/Sheets - iOS Segmented Style)
/// A more compact version for use in forms and sheets
struct CompactCategoryPicker: View {
    let categories: [Category]
    @Binding var selectedCategory: Category?
    var categoryColors: (Int) -> Color = { Color.categoryColor(for: $0) }
    
    var body: some View {
        let items: [ScrollableSegmentPicker<UUID>.SegmentItem] = categories.enumerated().map { index, category in
            ScrollableSegmentPicker<UUID>.SegmentItem(
                id: category.id,
                title: category.name,
                color: categoryColors(index)
            )
        }
        
        ScrollableSegmentPicker<UUID>(
            items: items,
            selection: Binding(
                get: { selectedCategory?.id },
                set: { newId in
                    selectedCategory = categories.first { $0.id == newId }
                }
            )
        )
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
                        .background(Color.primary)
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

// MARK: - Segmented Timeframe Picker (iOS 26 Style)
struct TimeframePicker: View {
    @Binding var selection: AppViewModel.Timeframe
    
    var body: some View {
        Picker("Timeframe", selection: $selection) {
            ForEach(AppViewModel.Timeframe.allCases, id: \.self) { timeframe in
                Text(timeframe.rawValue).tag(timeframe)
            }
        }
        .pickerStyle(.segmented)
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
                .foregroundColor(.primary)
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
                .foregroundColor(.primary)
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
                    .foregroundColor(.secondary)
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

// MARK: - Scale Button Style (iOS 26)
struct ScaleButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.95
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.smooth(duration: 0.2), value: configuration.isPressed)
    }
}

// MARK: - Exercise Card Island (for mega island container - no outer background)
struct ExerciseCardIsland: View {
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
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                // Main content
                VStack(alignment: .leading, spacing: 8) {
                    // Top row: Exercise name + PR badge
                    HStack(alignment: .center, spacing: 6) {
                        Text(exerciseName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(categoryColor)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        
                        if isPR {
                            Text("PR")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(
                                    LinearGradient(
                                        colors: [Color(hex: "f59e0b"), Color(hex: "ea580c")],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .clipShape(Capsule())
                        }
                    }
                    
                    // Bottom row: Weight + percent on left, chart on right
                    HStack(alignment: .center, spacing: 16) {
                        // Weight and percent gain
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(weight.formatted())
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                            Text("lbs")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.secondary)
                            
                            if let gain = percentGain, gain != 0 {
                                HStack(spacing: 2) {
                                    Image(systemName: gain > 0 ? "arrow.up.right" : "arrow.down.right")
                                        .font(.system(size: 9, weight: .semibold))
                                    Text("\(abs(gain).formatted())%")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .foregroundColor(gain > 0 ? .positiveGain : .negativeGain)
                                .padding(.leading, 4)
                            }
                        }
                        
                        Spacer()
                        
                        // Mini Chart on right side of info container
                        if let chartData = miniChartData, chartData.count > 1 {
                            MiniProgressChart(data: chartData, color: categoryColor)
                                .frame(width: 80, height: 32)
                        }
                    }
                }
                
                Spacer(minLength: 8)
                
                // Chevron centered vertically matching Add Exercise Menu
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(categoryColor.opacity(0.6))
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
            
            Divider()
                .padding(.leading, 16)
        }
    }
}

// MARK: - Health Metric Card Island (for mega island container)
struct HealthMetricCardIsland: View {
    let type: HealthMetricType
    let value: Double
    var subtitle: String? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                // Icon
                Image(systemName: type.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: type.color))
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(Color(hex: type.color).opacity(0.15))
                    )
                
                // Label and value
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(type.format(value: value))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)
                        
                        Text(type.unit)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            
            Divider()
                .padding(.leading, 16)
        }
    }
}

// MARK: - Workout Row Island (for mega island container)
struct WorkoutRowIsland: View {
    let workout: WorkoutSummary
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                // Activity icon
                Image(systemName: workout.activityIcon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: workout.activityColor))
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(Color(hex: workout.activityColor).opacity(0.15))
                    )
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.activityName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                    
                    HStack(spacing: 8) {
                        if workout.duration > 0 {
                            Label("\(Int(workout.duration / 60)) min", systemImage: "clock")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        
                        if workout.calories > 0 {
                            Label("\(Int(workout.calories)) cal", systemImage: "flame")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Spacer()
                
                // Time
                Text(workout.startDate, format: .dateTime.hour().minute())
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            
            Divider()
                .padding(.leading, 16)
        }
    }
}
