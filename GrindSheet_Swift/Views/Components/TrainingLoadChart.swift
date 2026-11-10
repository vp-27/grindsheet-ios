import SwiftUI
import Charts

/// The last 14 days of load as stacked bars (strength vs. cardio). Drag across to read a day.
struct TrainingLoadChart: View {
    let history: [TrainingLoadData.DailyLoad]
    
    @State private var selectedDate: Date?
    @State private var scrubHaptics = ScrubHaptics()
    
    private var selectedDay: TrainingLoadData.DailyLoad? {
        guard let selectedDate else { return nil }
        let day = Calendar.current.startOfDay(for: selectedDate)
        return history.first { $0.date == day }
    }
    
    private var hasCardio: Bool { history.contains { $0.cardioLoad > 0 } }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Last 14 days")
                    .font(.headline)
                Spacer()
                if let day = selectedDay {
                    Text(day.date, format: .dateTime.weekday(.abbreviated).month().day())
                        .font(.subheadline.weight(.semibold))
                } 
            }
            
            Group {
                if let day = selectedDay {
                    Text(day.totalLoad > 0
                         ? "Load \(Int(day.totalLoad.rounded())) · Strength \(Int(day.strengthLoad.rounded())) · Cardio \(Int(day.cardioLoad.rounded()))"
                         : "Rest day")
                } else {
                    Text("Touch and drag to see a day")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            
            Chart(history) { day in
                let dimmed = selectedDay.map { $0.date != day.date } ?? false
                
                BarMark(x: .value("Day", day.date, unit: .day), y: .value("Strength", day.strengthLoad))
                    .foregroundStyle(Color.brandColor)
                    .opacity(dimmed ? 0.35 : 1)
                    .accessibilityLabel("Strength, \(day.date.formatted(.dateTime.month().day()))")
                
                BarMark(x: .value("Day", day.date, unit: .day), y: .value("Cardio", day.cardioLoad))
                    .foregroundStyle(Color.healthWorkout)
                    .opacity(dimmed ? 0.35 : 1)
                    .accessibilityLabel("Cardio, \(day.date.formatted(.dateTime.month().day()))")
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { value in
                    if let date = value.as(Date.self) {
                        AxisValueLabel {
                            Text(date, format: .dateTime.weekday(.narrow))
                                .font(.caption2)
                                .foregroundStyle(Calendar.current.isDateInToday(date) ? Color.primary : Color.secondary)
                        }
                    }
                }
            }
            .chartYAxis(.hidden)
            .chartXSelection(value: $selectedDate)
            .frame(height: 130)
            .accessibilityLabel("Daily training load for the last 14 days")
            .onChange(of: selectedDay?.date) { previous, date in
                if let date {
                    if previous == nil { scrubHaptics.begin() }
                    scrubHaptics.move(to: date)
                } else {
                    scrubHaptics.end()
                }
            }
            
            HStack(spacing: 14) {
                legendItem("Strength", systemImage: "dumbbell.fill", color: .brandColor)
                if hasCardio {
                    legendItem("Cardio", systemImage: "heart.fill", color: .healthWorkout)
                }
            }
            .font(.caption)
        }
    }
    
    private func legendItem(_ title: String, systemImage: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(.secondary)
        }
    }
}
