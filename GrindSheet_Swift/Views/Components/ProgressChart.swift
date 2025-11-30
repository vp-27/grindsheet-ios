import SwiftUI
import Charts

// Helper struct for multi-line chart data points
struct MultiLineDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
    let series: String
}

// Scrub data for tooltip display - exposed to parent views
struct ChartScrubData: Equatable {
    let date: Date
    let values: [String: Double] // Series name -> value
    let percentageGain: Double? // Calculated percentage from start to this point
    let activeSeriesOnDate: Set<String>? // Which series were actually logged (not forward-filled)
    
    static func == (lhs: ChartScrubData, rhs: ChartScrubData) -> Bool {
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
    
    // Whether this is the "All" category view (affects scrubbing behavior)
    let isOverallView: Bool
    
    // Binding to communicate scrub state to parent
    @Binding var scrubData: ChartScrubData?
    
    // Scrubbing state
    @State private var isDragging = false
    @GestureState private var dragLocation: CGPoint = .zero
    
    init(
        data: [ProgressChartDataPoint],
        title: String? = nil,
        yAxisLabel: String = "Weight",
        isPercentage: Bool = false,
        accentColor: Color = Color(hex: "00ddc4"),
        showGradient: Bool = true,
        categoryColors: [String: Color] = [:],
        isOverallView: Bool = false,
        scrubData: Binding<ChartScrubData?> = .constant(nil)
    ) {
        self.data = data
        self.title = title
        self.yAxisLabel = yAxisLabel
        self.isPercentage = isPercentage
        self.accentColor = accentColor
        self.showGradient = showGradient
        self.categoryColors = categoryColors
        self.isOverallView = isOverallView
        self._scrubData = scrubData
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
                    yDomain: calculateYDomain(),
                    isOverallView: isOverallView,
                    scrubData: $scrubData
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
    let isOverallView: Bool
    
    // Binding to parent for scrub data
    @Binding var scrubData: ChartScrubData?
    
    @State private var selectedDataPoint: ProgressChartDataPoint?
    @State private var lastSelectedId: UUID?
    
    // Check if we're currently scrubbing
    private var isScrubbing: Bool {
        selectedDataPoint != nil
    }
    
    // Calculate percentage gain from start of data to a specific point
    private func calculatePercentageGain(to point: ProgressChartDataPoint) -> Double? {
        guard let pointValues = point.categoryValues,
              let firstPoint = data.first,
              let firstValues = firstPoint.categoryValues else { return nil }
        
        var totalGain = 0.0
        var validCount = 0
        
        for (series, endValue) in pointValues {
            if let startValue = firstValues[series], startValue > 0 {
                let gain = ((endValue - startValue) / startValue) * 100
                totalGain += gain
                validCount += 1
            }
        }
        
        return validCount > 0 ? totalGain / Double(validCount) : nil
    }
    
    var body: some View {
        VStack(spacing: 8) {
            // Chart only - tooltip moved to parent
            chartWithScrubbing
            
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
    
    // Find the closest data point to an x position
    private func findClosestDataPoint(at location: CGPoint, in geometry: GeometryProxy, using proxy: ChartProxy) -> ProgressChartDataPoint? {
        guard let plotFrame = proxy.plotFrame else { return nil }
        
        // Convert the x position to a date value
        let xPosition = location.x - geometry[plotFrame].origin.x
        guard let date: Date = proxy.value(atX: xPosition) else { return nil }
        
        // Find the closest data point
        return data.min(by: { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) })
    }
    
    // Get the last date in the data for end point detection
    private var lastDate: Date? {
        data.map { $0.date }.max()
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
            }
            
            // Dot touch points - only show for series that were actually logged on each date
            ForEach(data) { dataPoint in
                if let categoryValues = dataPoint.categoryValues,
                   let activeSeries = dataPoint.activeSeriesOnDate {
                    ForEach(Array(activeSeries), id: \.self) { series in
                        if let value = categoryValues[series] {
                            let seriesColor = categoryColors[series] ?? accentColor
                            PointMark(
                                x: .value("Date", dataPoint.date),
                                y: .value("Value", value)
                            )
                            .foregroundStyle(seriesColor)
                            .symbolSize(isScrubbing ? 20 : 35)
                        }
                    }
                }
            }
            
            // End point markers with white center (showing latest progression)
            if let lastDate = lastDate, !isScrubbing {
                ForEach(allSeries, id: \.self) { series in
                    let seriesData = multiLineData.filter { $0.series == series }.sorted { $0.date < $1.date }
                    if let lastPoint = seriesData.last, Calendar.current.isDate(lastPoint.date, inSameDayAs: lastDate) {
                        let seriesColor = categoryColors[series] ?? accentColor
                        // Outer colored circle
                        PointMark(
                            x: .value("Date", lastPoint.date),
                            y: .value("Value", lastPoint.value)
                        )
                        .foregroundStyle(seriesColor)
                        .symbolSize(80)
                        
                        // Inner white circle
                        PointMark(
                            x: .value("Date", lastPoint.date),
                            y: .value("Value", lastPoint.value)
                        )
                        .foregroundStyle(.white)
                        .symbolSize(35)
                    }
                }
            }
            
            // Scrub indicator line and points
            if let point = selectedDataPoint {
                RuleMark(x: .value("Date", point.date))
                    .foregroundStyle(Color.gray.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                
                // Point markers at scrub position
                // In overall view: show ALL series; in category view: show only active series
                if let values = point.categoryValues {
                    let seriesToShow: [String] = {
                        if isOverallView {
                            // Overall view: show all series
                            return Array(values.keys)
                        } else {
                            // Category view: only show active series on this date
                            if let activeSeries = point.activeSeriesOnDate {
                                return Array(activeSeries)
                            }
                            return Array(values.keys)
                        }
                    }()
                    
                    ForEach(seriesToShow.sorted(), id: \.self) { series in
                        if let value = values[series] {
                            PointMark(
                                x: .value("Date", point.date),
                                y: .value("Value", value)
                            )
                            .foregroundStyle(categoryColors[series] ?? accentColor)
                            .symbolSize(80)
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
                                    
                                    // Update parent binding with scrub data
                                    if let values = closest.categoryValues {
                                        scrubData = ChartScrubData(
                                            date: closest.date,
                                            values: values,
                                            percentageGain: calculatePercentageGain(to: closest),
                                            activeSeriesOnDate: closest.activeSeriesOnDate
                                        )
                                    }
                                }
                            }
                            .onEnded { _ in
                                // Light haptic on release
                                let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                                impactFeedback.impactOccurred()
                                
                                selectedDataPoint = nil
                                lastSelectedId = nil
                                scrubData = nil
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
