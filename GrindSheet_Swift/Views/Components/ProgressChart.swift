import Charts
import SwiftUI

/// A weight trend for a single lift. Each mark represents a day with a logged weight.
struct ProgressChart: View {
    let points: [ProgressChartDataPoint]
    let color: Color
    let unit: String
    @Binding var selection: Date?

    @State private var scrubHaptics = ScrubHaptics()

    private var selectedPoint: ProgressChartDataPoint? {
        ProgressChartDataPoint.closest(to: selection, in: points)
    }

    var body: some View {
        Chart {
            YearMarkers(dates: points.map(\.date))
            
            ForEach(points) { point in
                LineMark(x: .value("Date", point.date), y: .value("Weight (\(unit))", point.weight))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                PointMark(x: .value("Date", point.date), y: .value("Weight (\(unit))", point.weight))
                    .foregroundStyle(color)
                    .symbolSize(24)
            }

            if let point = selectedPoint {
                RuleMark(x: .value("Selected date", point.date))
                    .foregroundStyle(.secondary.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .accessibilityHidden(true)

                PointMark(x: .value("Date", point.date), y: .value("Selected weight", point.weight))
                    .foregroundStyle(color)
                    .symbolSize(90)
                    .accessibilityHidden(true)
            }
        }
        .chartXScale(range: .plotDimension(padding: 5))
        .chartYScale(domain: .automatic(includesZero: false), range: .plotDimension(padding: 5))
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4))
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                if let date = value.as(Date.self) {
                    AxisValueLabel {
                        Text(date.chartAxisLabel())
                    }
                }
            }
        }
        .accessibilityLabel("Heaviest logged weight by day, in \(unit)")
        .chartXSelection(value: $selection)
        .onChange(of: selectedPoint?.date) { previous, date in
            if let date {
                if previous == nil { scrubHaptics.begin() }
                scrubHaptics.move(to: date)
            } else {
                scrubHaptics.end()
            }
        }
    }
}

// MARK: - Year markers

/// A faint line and the year label where a chart crosses into a new year.
struct YearMarkers: ChartContent {
    let dates: [Date]
    
    var body: some ChartContent {
        let boundaries = Calendar.current.yearStarts(
            after: dates.min() ?? .now,
            through: dates.max() ?? .now
        )
        ForEach(boundaries, id: \.self) { boundary in
            RuleMark(x: .value("New year", boundary))
                .foregroundStyle(.secondary.opacity(0.35))
                .lineStyle(StrokeStyle(lineWidth: 1))
                .annotation(position: .overlay, alignment: .topLeading, spacing: 4) {
                    Text(boundary.formatted(.dateTime.year()))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                }
                .accessibilityHidden(true)
        }
    }
}
