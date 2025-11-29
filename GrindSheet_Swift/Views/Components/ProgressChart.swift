import SwiftUI
import Charts

struct ProgressChart: View {
    let data: [ProgressChartDataPoint]
    let title: String?
    let yAxisLabel: String
    let isPercentage: Bool
    let accentColor: Color
    let showGradient: Bool
    
    // For multi-line charts
    let categoryColors: [String: Color]
    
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
    
    private var maxValue: Double {
        data.compactMap { point in
            if let categoryValues = point.categoryValues {
                return categoryValues.values.max()
            }
            return isPercentage ? point.percentGain : point.weight
        }.max() ?? 100
    }
    
    private var minValue: Double {
        data.compactMap { point in
            if let categoryValues = point.categoryValues {
                return categoryValues.values.min()
            }
            return isPercentage ? point.percentGain : point.weight
        }.min() ?? 0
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
                    
                    if !data.isEmpty {
                        // Show trend indicator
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
            } else {
                Chart {
                    ForEach(data) { point in
                        if let categoryValues = point.categoryValues {
                            // Multi-line chart with category colors
                            ForEach(categoryValues.sorted(by: { $0.key < $1.key }), id: \.key) { category, value in
                                LineMark(
                                    x: .value("Date", point.date),
                                    y: .value("Value", value)
                                )
                                .foregroundStyle(categoryColors[category] ?? accentColor)
                                .interpolationMethod(.catmullRom)
                                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                
                                PointMark(
                                    x: .value("Date", point.date),
                                    y: .value("Value", value)
                                )
                                .foregroundStyle(categoryColors[category] ?? accentColor)
                                .symbolSize(40)
                            }
                        } else {
                            // Single-line chart with gradient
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
                            
                            PointMark(
                                x: .value("Date", point.date),
                                y: .value("Value", yValue)
                            )
                            .foregroundStyle(accentColor)
                            .symbolSize(50)
                        }
                    }
                }
                .chartYScale(domain: (minValue * 0.9)...(maxValue * 1.1))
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
                
                // Legend for multi-category charts
                if !categoryColors.isEmpty && data.first?.categoryValues != nil {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(categoryColors.sorted(by: { $0.key < $1.key }), id: \.key) { category, color in
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(color)
                                        .frame(width: 8, height: 8)
                                    Text(category)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor.secondarySystemBackground))
                .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)
        )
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
