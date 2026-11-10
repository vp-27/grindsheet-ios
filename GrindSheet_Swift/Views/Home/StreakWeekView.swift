import SwiftUI

/// A compact week summary for the streak popover.
struct StreakWeekView: View {
    let workoutDates: Set<Date>

    private let calendar = Calendar.current

    private var week: [Date] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: .now)?.start else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        let days = week
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("This week")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(days.filter { workoutDates.contains($0) }.count) of 7 days")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack {
                ForEach(days, id: \.self) { date in
                    let trained = workoutDates.contains(date)
                    let today = calendar.isDateInToday(date)
                    VStack(spacing: 4) {
                        Text(date, format: .dateTime.weekday(.narrow))
                            .fontWeight(today ? .bold : .regular)
                        Image(systemName: trained ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(trained ? Color.brandColor : today ? .primary : .secondary)
                    }
                    .font(.caption)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(date, format: .dateTime.weekday(.wide).month().day()))
                    .accessibilityValue(trained ? "Trained" : "No workout")
                }
            }
        }
        .padding(.horizontal, 4)
    }
}
