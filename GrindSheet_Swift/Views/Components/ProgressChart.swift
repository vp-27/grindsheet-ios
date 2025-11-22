import SwiftUI
import Charts

struct ProgressChart: View {
    let data: [ProgressChartDataPoint]
    let title: String?
    let yAxisLabel: String
    let isPercentage: Bool
    
    // For multi-line charts
    let categoryColors: [String: Color]
    
    init(data: [ProgressChartDataPoint], title: String? = nil, yAxisLabel: String = "Weight", isPercentage: Bool = false, categoryColors: [String: Color] = [:]) {
        self.data = data
        self.title = title
        self.yAxisLabel = yAxisLabel
        self.isPercentage = isPercentage
        self.categoryColors = categoryColors
    }
    
    var body: some View {
        VStack(alignment: .leading) {
            if let title = title {
                Text(title)
                    .font(.headline)
                    .padding(.bottom, 4)
            }
            
            if data.isEmpty {
                ContentUnavailableView("No Data", systemImage: "chart.xyaxis.line")
            } else {
                Chart {
                    ForEach(data) { point in
                        if let categoryValues = point.categoryValues {
                            // Multi-line chart
                            ForEach(categoryValues.sorted(by: { $0.key < $1.key }), id: \.key) { category, value in
                                LineMark(
                                    x: .value("Date", point.date),
                                    y: .value("Value", value)
                                )
                                .foregroundStyle(categoryColors[category] ?? .blue)
                                .interpolationMethod(.catmullRom)
                            }
                        } else {
                            // Single-line chart
                            LineMark(
                                x: .value("Date", point.date),
                                y: .value("Value", isPercentage ? (point.percentGain ?? 0) : (point.weight ?? 0))
                            )
                            .foregroundStyle(Color.blue)
                            .interpolationMethod(.catmullRom)
                            
                            if !isPercentage {
                                PointMark(
                                    x: .value("Date", point.date),
                                    y: .value("Value", point.weight ?? 0)
                                )
                                .foregroundStyle(Color.blue)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { value in
                        if let date = value.as(Date.self) {
                            AxisValueLabel(format: .dateTime.month().day())
                        }
                    }
                }
                .frame(height: 250)
            }
        }
        .padding()
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(12)
    }
}
