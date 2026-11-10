import SwiftUI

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
        HStack(spacing: 6) {
            Image(systemName: "flame.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(hasLoggedToday ? Color.brandColor : Color.secondary)

            Text(streak.formatted())
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .contentTransition(.numericText())
                .foregroundStyle(.primary)
        }
    }
}


// MARK: - Scrollable Segment Picker (iOS 26 Native Style with Colors)
/// A horizontally scrollable segmented picker that mimics iOS 26 native style
/// but supports individual colors per segment and more items than a standard segmented control
struct ScrollableSegmentPicker<T: Hashable>: View {
    let items: [SegmentItem]
    @Binding var selection: T?
    var showAllOption: Bool = false
    var allOptionTitle: String = "All"
    var showBackground: Bool = true  // Set to false when used inside Forms
    
    
    struct SegmentItem: Identifiable {
        let id: T
        let title: String
        /// Fill/tint when selected.
        let color: Color
        /// Label colour when not selected (readable on the page); defaults to `color`.
        let textColor: Color
        
        init(id: T, title: String, color: Color = .primary, textColor: Color? = nil) {
            self.id = id
            self.title = title
            self.color = color
            self.textColor = textColor ?? color
        }
    }
    
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    if showAllOption {
                        segmentButton(
                            id: nil,
                            title: allOptionTitle,
                            color: .primary,
                            textColor: .primary,
                            isSelected: selection == nil
                        )
                        .id("all")
                    }

                    ForEach(items) { item in
                        segmentButton(
                            id: item.id,
                            title: item.title,
                            color: item.color,
                            textColor: item.textColor,
                            isSelected: selection == item.id
                        )
                        .id(item.id)
                    }
                }
                .padding(showBackground ? 4 : 0)
                .background(showBackground ? Color.cardSurface : Color.clear, in: Capsule())
            }
            .scrollIndicators(.hidden)
            .onChange(of: selection, initial: true) { oldValue, newValue in
                withAnimation(oldValue == newValue ? nil : .smooth) {
                    if let newValue {
                        proxy.scrollTo(newValue, anchor: .center)
                    } else if showAllOption {
                        proxy.scrollTo("all", anchor: .leading)
                    }
                }
            }
        }
    }

    private func segmentButton(id: T?, title: String, color: Color, textColor: Color, isSelected: Bool) -> some View {
        Button {
            // One crisp tick when the choice actually changes (re-tapping the active chip is silent)
            if !isSelected { Haptics.selection() }
            
            withAnimation(.smooth(duration: 0.4, extraBounce: 0.08)) {
                selection = id
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.primary : textColor)
                .fixedSize()
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background {
                    if isSelected {
                        Capsule().fill(id == nil ? Color.primary.opacity(0.12) : color.opacity(0.22))
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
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
                .font(.body.weight(.semibold))
                .foregroundColor(.primary)
            
            Text(message)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            if let action = action, let actionTitle = actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.subheadline.weight(.semibold))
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
    /// Fill identity (mini chart, selection tint).
    let categoryColor: Color
    /// Readable-as-text variant for the name.
    let categoryTextColor: Color
    let percentGain: Double?
    let isPR: Bool
    let miniChartData: [Double]?
    
    @EnvironmentObject private var appViewModel: AppViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                // Main content
                VStack(alignment: .leading, spacing: 8) {
                    // Top row: Exercise name + PR badge
                    HStack(alignment: .center, spacing: 6) {
                        Text(exerciseName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(categoryTextColor)
                            .lineLimit(2)

                        if isPR {
                            Label("PR", systemImage: "trophy.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.quaternary, in: Capsule())
                                .accessibilityLabel("Personal record")
                        }
                    }

                    // Bottom row: Weight + percent on left, chart on right
                    HStack(alignment: .center, spacing: 16) {
                        // Weight and percent gain
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(appViewModel.weightUnit.format(weight))
                                .font(.system(.title, design: .rounded, weight: .bold))
                                .foregroundColor(.primary)
                            Text(appViewModel.weightUnit.symbol)
                                .font(.footnote.weight(.medium))
                                .foregroundColor(.secondary)
                            
                            if let gain = percentGain, gain != 0 {
                                HStack(spacing: 2) {
                                    Image(systemName: gain > 0 ? "arrow.up.right" : "arrow.down.right")
                                        .font(.system(size: 9, weight: .semibold))
                                    Text("\(abs(gain).formatted())%")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(gain > 0 ? Color.positiveGain : Color.negativeGain)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background((gain > 0 ? Color.positiveGain : Color.negativeGain).opacity(0.14), in: Capsule())
                                .padding(.leading, 4)
                            }
                        }
                        
                        Spacer()
                        
                        // Mini Chart on right side of info container
                        // A flat line says nothing, so only draw it when the weight actually moved
                        if let chartData = miniChartData, chartData.count > 1, Set(chartData).count > 1 {
                            MiniProgressChart(data: chartData, color: categoryColor)
                                .frame(width: 80, height: 32)
                        }
                    }
                }
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
            
            Divider()
                .padding(.leading, 16)
        }
    }
}

// MARK: - Inline Search Field
/// A search capsule that appears when search starts and goes away with Cancel. Focuses itself on appear.
struct InlineSearchField: View {
    @Binding var text: String
    let prompt: String
    let onClose: () -> Void
    
    @FocusState private var isFocused: Bool
    
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                
                TextField(prompt, text: $text)
                    .focused($isFocused)
                    .submitLabel(.search)
                    .onSubmit { isFocused = false }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                
                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            
            Button("Cancel", action: onClose)
                .foregroundStyle(Color.brandColor)
        }
        .task {
            await Task.yield()
            isFocused = true
        }
    }
}
