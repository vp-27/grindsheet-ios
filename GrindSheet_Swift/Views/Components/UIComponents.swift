import SwiftUI

// MARK: - Preference Key for Scroll Offset
private struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}


// MARK: - Mini Progress Chart
struct MiniProgressChart: View {
    let data: [Double]
    let color: Color
    
    var body: some View {
        GeometryReader { geometry in
            let points = chartPoints(in: geometry.size)
            
            // Line
            Path { path in
                guard let first = points.first else { return }
                path.move(to: first)
                for point in points.dropFirst() {
                    path.addLine(to: point)
                }
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            
            // Gradient fill under the line
            Path { path in
                guard let first = points.first, let last = points.last else { return }
                path.move(to: CGPoint(x: first.x, y: geometry.size.height))
                path.addLine(to: first)
                for point in points.dropFirst() {
                    path.addLine(to: point)
                }
                path.addLine(to: CGPoint(x: last.x, y: geometry.size.height))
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
    
    /// Normalised points (10% vertical padding) shared by the line and the fill.
    private func chartPoints(in size: CGSize) -> [CGPoint] {
        let minVal = data.min() ?? 0
        let maxVal = data.max() ?? 1
        let range = maxVal - minVal > 0 ? maxVal - minVal : 1
        
        return data.enumerated().map { index, value in
            let x = size.width * CGFloat(index) / CGFloat(max(1, data.count - 1))
            let y = size.height - (size.height * 0.8) * CGFloat((value - minVal) / range) - size.height * 0.1
            return CGPoint(x: x, y: y)
        }
    }
}

// MARK: - Streak Badge
struct StreakBadge: View {
    let streak: Int
    let hasLoggedToday: Bool
    
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "flame.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(
                    streak > 0 && hasLoggedToday ?
                    LinearGradient(colors: [.orange, .red], startPoint: .bottom, endPoint: .top) :
                    LinearGradient(colors: [.gray, .gray], startPoint: .bottom, endPoint: .top)
                )
                .shadow(color: streak > 0 && hasLoggedToday ? .orange.opacity(0.5) : .clear, radius: 3)
            
            Text("\(streak)")
                .scaledFont(size: 15, weight: .bold, design: .rounded)
                .foregroundColor(streak > 0 && hasLoggedToday ? .orange : .secondary)
        }
        .padding(.horizontal, 4)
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
                GlassEffectContainer(spacing: 6) {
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
                }
                .padding(.horizontal, showBackground ? 5 : 0)
                .padding(.vertical, showBackground ? 5 : 0)
                .background(
                    GeometryReader { geo in
                        Group {
                            if showBackground {
                                Capsule()
                                    .fill(Color.cardSurface)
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
            // One crisp tick when the choice actually changes (re-tapping the active chip is silent)
            if !isSelected { Haptics.selection() }
            
            withAnimation(.smooth(duration: 0.4, extraBounce: 0.08)) {
                selection = id
            }
        } label: {
            Text(title)
                .scaledFont(size: 13, weight: isSelected ? .semibold : .medium, design: .rounded)
                .foregroundColor(isSelected ? selectedTextColor(for: color) : color.opacity(0.9))
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .contentShape(Capsule())
                // Liquid Glass chip: the selected one is tinted with its category colour
                .glassEffect(
                    isSelected ? .regular.tint(color).interactive() : .regular.interactive(),
                    in: .capsule
                )
        }
        .buttonStyle(.plain)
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
                .scaledFont(size: 18, weight: .semibold)
                .foregroundColor(.primary)
            
            Text(message)
                .scaledFont(size: 14)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            if let action = action, let actionTitle = actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .scaledFont(size: 14, weight: .semibold)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .tint(.brandColor)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .appCard(cornerRadius: Radius.xl)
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
                .scaledFont(size: 16)
            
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
    @EnvironmentObject private var appViewModel: AppViewModel
    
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
                            .scaledFont(size: 15, weight: .semibold)
                            .foregroundColor(categoryColor)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        
                        if isPR {
                            Text("PR")
                                .scaledFont(size: 10, weight: .bold)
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
                            Text(appViewModel.weightUnit.format(weight))
                                .scaledFont(size: 24, weight: .bold, design: .rounded)
                                .foregroundColor(.primary)
                            Text(appViewModel.weightUnit.symbol)
                                .scaledFont(size: 13, weight: .medium)
                                .foregroundColor(.secondary)
                            
                            if let gain = percentGain, gain != 0 {
                                HStack(spacing: 2) {
                                    Image(systemName: gain > 0 ? "arrow.up.right" : "arrow.down.right")
                                        .font(.system(size: 9, weight: .semibold))
                                    Text("\(abs(gain).formatted())%")
                                        .scaledFont(size: 12, weight: .semibold)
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
                        .scaledFont(size: 13, weight: .medium)
                        .foregroundColor(.secondary)
                    
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(type.format(value: value))
                            .scaledFont(size: 20, weight: .bold, design: .rounded)
                            .foregroundColor(.primary)
                        
                        Text(type.unit)
                            .scaledFont(size: 12, weight: .medium)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundColor(.secondary)
                }
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: type.color).opacity(0.4))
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
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundColor(.primary)
                    
                    HStack(spacing: 8) {
                        if workout.duration > 0 {
                            Label("\(Int(workout.duration / 60)) min", systemImage: "clock")
                                .scaledFont(size: 12, weight: .medium)
                                .foregroundColor(.secondary)
                        }
                        
                        if workout.calories > 0 {
                            Label("\(Int(workout.calories)) cal", systemImage: "flame")
                                .scaledFont(size: 12, weight: .medium)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Spacer()
                
                // Time
                VStack(alignment: .trailing, spacing: 2) {
                    Text(workout.startDate, format: .dateTime.hour().minute())
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundColor(.secondary)
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(hex: workout.activityColor).opacity(0.4))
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

// MARK: - Inline Search Field
/// Glass search capsule for pages that hide the navigation bar (Home, History), where the
/// system `.searchable` field has nowhere to live. Focuses itself when it appears.
struct InlineSearchField: View {
    @Binding var text: String
    let prompt: String
    let onClose: () -> Void
    
    @FocusState private var isFocused: Bool
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            
            TextField(prompt, text: $text)
                .focused($isFocused)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
            
            Button("Cancel", action: onClose)
                .font(.subheadline)
                .foregroundColor(.brandColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .onAppear { isFocused = true }
    }
}
