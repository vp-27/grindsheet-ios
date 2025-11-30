import SwiftUI
import Charts

// Helper struct for multi-line chart data points
struct MultiLineDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
    let series: String
}

// Scrub data for tooltip display
struct ScrubData: Equatable {
    let date: Date
    let values: [String: Double] // Series name -> value
    
    static func == (lhs: ScrubData, rhs: ScrubData) -> Bool {
        lhs.date == rhs.date
    }
}

struct ProgressChart: View {
    let data: [ProgressChartDataPoint]
    let title: String?
    let yAxisLabel: String
    let isPercentage: Bool
    let accentColor: Color
    let showGradient: Bool
    
    // For multi-line charts
    let categoryColors: [String: Color]
    
    // Scrubbing state
    @State private var scrubData: ScrubData?
    @State private var isDragging = false
    @GestureState private var dragLocation: CGPoint = .zero
    
    init(
        data: [ProgressChartDataPoint],
        title: String? = nil,
        yAxisLabel: String = "Weight",
        isPercentage: Bool = false,
        accentColor: Color = Color(hex: "00ddc4"),
        showGradient: Bool = true,
        categoryColors: [String: Color] = [:]
    ) {
        self.data = data
        self.title = title
        self.yAxisLabel = yAxisLabel
        self.isPercentage = isPercentage
        self.accentColor = accentColor
        self.showGradient = showGradient
        self.categoryColors = categoryColors
    }
    
    // Check if this is multi-line data
    private var isMultiLine: Bool {
        data.first?.categoryValues != nil
    }
    
    // Sorted data for scrubbing
    private var sortedData: [ProgressChartDataPoint] {
        data.sorted { $0.date < $1.date }
    }
    
    // Flatten categoryValues into individual data points for multi-line charts
    private var multiLineData: [MultiLineDataPoint] {
        var points: [MultiLineDataPoint] = []
        for point in data {
            if let categoryValues = point.categoryValues {
                for (series, value) in categoryValues {
                    points.append(MultiLineDataPoint(
                        date: point.date,
                        value: value,
                        series: series
                    ))
                }
            }
        }
        return points
    }
    
    // Get all unique series names
    private var allSeries: [String] {
        var series = Set<String>()
        for point in data {
            if let categoryValues = point.categoryValues {
                series.formUnion(categoryValues.keys)
            }
        }
        return series.sorted()
    }
    
    private var maxValue: Double {
        if isMultiLine {
            return multiLineData.map { $0.value }.max() ?? 100
        }
        return data.compactMap { isPercentage ? $0.percentGain : $0.weight }.max() ?? 100
    }
    
    private var minValue: Double {
        if isMultiLine {
            return multiLineData.map { $0.value }.min() ?? 0
        }
        return data.compactMap { isPercentage ? $0.percentGain : $0.weight }.min() ?? 0
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title = title {
                HStack {
                    Text(title)
                        .font(.headline)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                    
                    Spacer()
                    
                    if !data.isEmpty && !isMultiLine {
                        // Show trend indicator only for single-line charts
                        if let trend = calculateTrend() {
                            HStack(spacing: 4) {
                                Image(systemName: trend >= 0 ? "arrow.up.right" : "arrow.down.right")
                                    .font(.caption.bold())
                                Text("\(abs(trend), specifier: "%.1f")%")
                                    .font(.caption.bold())
                            }
                            .foregroundColor(trend >= 0 ? .green : .red)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                (trend >= 0 ? Color.green : Color.red)
                                    .opacity(0.15)
                            )
                            .cornerRadius(8)
                        }
                    }
                }
            }
            
            if data.isEmpty {
                // Modern empty state
                VStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .fill(accentColor.opacity(0.1))
                            .frame(width: 80, height: 80)
                        
                        Image(systemName: "chart.xyaxis.line")
                            .font(.system(size: 32))
                            .foregroundColor(accentColor.opacity(0.6))
                    }
                    
                    VStack(spacing: 4) {
                        Text("No Data Yet")
                            .font(.headline)
                            .foregroundColor(.primary)
                        Text("Start logging workouts to see your progress")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 200)
            } else if isMultiLine {
                // Multi-line chart using series
                ScrubbableMultiLineChart(
                    data: sortedData,
                    multiLineData: multiLineData,
                    allSeries: allSeries,
                    categoryColors: categoryColors,
                    accentColor: accentColor,
                    isPercentage: isPercentage,
                    yDomain: calculateYDomain()
                )
            } else {
                // Single-line chart
                singleLineChart
            }
        }
        .padding(.vertical, 12)
        .padding(.leading, 4)
        .padding(.trailing, 16)
    }
    
    // MARK: - Single-Line Chart
    private var singleLineChart: some View {
        Chart {
            ForEach(Array(data.enumerated()), id: \.element.id) { index, point in
                let yValue = isPercentage ? (point.percentGain ?? 0) : (point.weight ?? 0)
                
                if showGradient {
                    AreaMark(
                        x: .value("Date", point.date),
                        y: .value("Value", yValue)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [accentColor.opacity(0.3), accentColor.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)
                }
                
                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Value", yValue)
                )
                .foregroundStyle(accentColor)
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                
                // Only show point at the last data point
                if index == data.count - 1 {
                    PointMark(
                        x: .value("Date", point.date),
                        y: .value("Value", yValue)
                    )
                    .foregroundStyle(accentColor)
                    .symbolSize(50)
                }
            }
        }
        .chartYScale(domain: calculateYDomain())
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                    .foregroundStyle(Color.gray.opacity(0.2))
                AxisValueLabel {
                    if let val = value.as(Double.self) {
                        if isPercentage {
                            Text("\(val, specifier: "%.0f")%")
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        } else {
                            Text("\(val, specifier: "%.0f")")
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                }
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
    }
    
    // MARK: - Helpers
    private func calculateYDomain() -> ClosedRange<Double> {
        let min = minValue
        let max = maxValue
        
        // Add some padding
        let range = max - min
        let padding = range * 0.1
        
        // Handle edge cases
        if range == 0 {
            return (min - 10)...(max + 10)
        }
        
        return (min - padding)...(max + padding)
    }
    
    private func calculateTrend() -> Double? {
        guard data.count >= 2 else { return nil }
        let sortedData = data.sorted { $0.date < $1.date }
        
        guard let firstValue = sortedData.first.flatMap({ isPercentage ? $0.percentGain : $0.weight }),
              let lastValue = sortedData.last.flatMap({ isPercentage ? $0.percentGain : $0.weight }),
              firstValue != 0 else {
            return nil
        }
        
        return ((lastValue - firstValue) / firstValue) * 100
    }
}

// MARK: - Scrubbable Multi-Line Chart
struct ScrubbableMultiLineChart: View {
    let data: [ProgressChartDataPoint]
    let multiLineData: [MultiLineDataPoint]
    let allSeries: [String]
    let categoryColors: [String: Color]
    let accentColor: Color
    let isPercentage: Bool
    let yDomain: ClosedRange<Double>
    
    @State private var selectedDataPoint: ProgressChartDataPoint?
    @State private var lastSelectedId: UUID?
    
    // Check if we're currently scrubbing
    private var isScrubbing: Bool {
        selectedDataPoint != nil
    }
    
    var body: some View {
        VStack(spacing: 8) {
            // Chart with tooltip overlay
            ZStack(alignment: .bottom) {
                chartWithScrubbing
                
                // Tooltip - appears when scrubbing, positioned at bottom of chart
                if let point = selectedDataPoint, let values = point.categoryValues {
                    scrubTooltip(date: point.date, values: values)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 40) // Position above x-axis
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.1), value: point.id)
                }
            }
            .zIndex(100) // Ensure tooltip appears above other elements
            
            // Legend - below chart (hidden when scrubbing)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(allSeries, id: \.self) { series in
                        if let color = categoryColors[series] {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(color)
                                    .frame(width: 8, height: 8)
                                Text(series)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
            .opacity(isScrubbing ? 0 : 1)
            .frame(minHeight: 24)
        }
        .animation(.easeInOut(duration: 0.15), value: isScrubbing)
    }
    
    // MARK: - Scrub Tooltip (Vertical, detailed)
    private func scrubTooltip(date: Date, values: [String: Double]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Date header
            Text(date, format: .dateTime.month(.abbreviated).day().year())
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(.primary)
            
            // Values for each series
            ForEach(values.sorted(by: { $0.key < $1.key }), id: \.key) { series, value in
                HStack(spacing: 8) {
                    Circle()
                        .fill(categoryColors[series] ?? accentColor)
                        .frame(width: 8, height: 8)
                    
                    Text(series)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    Spacer()
                    
                    Text(isPercentage ? "\(value, specifier: "%.1f")%" : "\(value, specifier: "%.0f") lbs")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.1), radius: 8, y: 4)
        )
    }
    
    // Find the closest data point to an x position
    private func findClosestDataPoint(at location: CGPoint, in geometry: GeometryProxy, using proxy: ChartProxy) -> ProgressChartDataPoint? {
        guard let plotFrame = proxy.plotFrame else { return nil }
        
        // Convert the x position to a date value
        let xPosition = location.x - geometry[plotFrame].origin.x
        guard let date: Date = proxy.value(atX: xPosition) else { return nil }
        
        // Find the closest data point
        return data.min(by: { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) })
    }
    
    // MARK: - Chart with Scrubbing
    private var chartWithScrubbing: some View {
        Chart {
            // Draw all lines
            ForEach(allSeries, id: \.self) { series in
                let seriesData = multiLineData.filter { $0.series == series }.sorted { $0.date < $1.date }
                let seriesColor = categoryColors[series] ?? accentColor
                
                ForEach(seriesData) { point in
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Value", point.value),
                        series: .value("Series", series)
                    )
                    .foregroundStyle(seriesColor)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
                
                // Add end point marker for each series (only when not scrubbing)
                if !isScrubbing, let lastPoint = seriesData.last {
                    PointMark(
                        x: .value("Date", lastPoint.date),
                        y: .value("Value", lastPoint.value)
                    )
                    .foregroundStyle(seriesColor)
                    .symbolSize(30)
                }
            }
            
            // Scrub indicator line and points
            if let point = selectedDataPoint {
                RuleMark(x: .value("Date", point.date))
                    .foregroundStyle(Color.gray.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                
                // Point markers at scrub position for each series
                if let values = point.categoryValues {
                    ForEach(values.sorted(by: { $0.key < $1.key }), id: \.key) { series, value in
                        PointMark(
                            x: .value("Date", point.date),
                            y: .value("Value", value)
                        )
                        .foregroundStyle(categoryColors[series] ?? accentColor)
                        .symbolSize(80)
                        .annotation(position: .top) {
                            // Empty annotation to ensure points are visible
                            EmptyView()
                        }
                    }
                }
            }
        }
        .chartYScale(domain: yDomain)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                    .foregroundStyle(Color.gray.opacity(0.2))
                AxisValueLabel {
                    if let val = value.as(Double.self) {
                        if isPercentage {
                            Text("\(val, specifier: "%.0f")%")
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        } else {
                            Text("\(val, specifier: "%.0f")")
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                }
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
        .chartLegend(.hidden)
        .frame(height: 220)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if let closest = findClosestDataPoint(at: value.location, in: geometry, using: proxy) {
                                    // Haptic feedback when moving to a new point
                                    if lastSelectedId != closest.id {
                                        let selectionFeedback = UISelectionFeedbackGenerator()
                                        selectionFeedback.selectionChanged()
                                        lastSelectedId = closest.id
                                    }
                                    selectedDataPoint = closest
                                }
                            }
                            .onEnded { _ in
                                // Light haptic on release
                                let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                                impactFeedback.impactOccurred()
                                
                                selectedDataPoint = nil
                                lastSelectedId = nil
                            }
                    )
            }
        }
    }
}

// MARK: - Compact Chart Variant
struct CompactProgressChart: View {
    let data: [ProgressChartDataPoint]
    let color: Color
    
    var body: some View {
        if data.isEmpty {
            Rectangle()
                .fill(color.opacity(0.1))
                .frame(height: 40)
                .overlay(
                    Text("No data")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                )
        } else {
            Chart {
                ForEach(data) { point in
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Value", point.weight ?? 0)
                    )
                    .foregroundStyle(color)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 40)
        }
    }
}
