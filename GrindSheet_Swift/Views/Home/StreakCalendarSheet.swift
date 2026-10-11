import SwiftUI

// MARK: - Streak Calendar Sheet
struct StreakCalendarSheet: View {
    let streak: Int
    let hasLoggedToday: Bool
    let workoutDates: Set<Date>
    
    @Environment(\.dismiss) private var dismiss
    @State private var displayedMonth: Date = Date()
    
    private let calendar = Calendar.current
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Streak Hero
                    streakHeroSection
                    
                    // Calendar
                    calendarSection
                    
                    // Stats
                    statsSection
                }
                .padding(20)
            }
            .navigationTitle("Workout Streak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
    
    // MARK: - Streak Hero
    private var streakHeroSection: some View {
        VStack(spacing: 12) {
            // Large flame with glow
            ZStack {
                // Glow effect
                if streak > 0 && hasLoggedToday {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 80))
                        .foregroundStyle(
                            LinearGradient(colors: [.orange, .red], startPoint: .bottom, endPoint: .top)
                        )
                        .blur(radius: 20)
                        .opacity(0.6)
                }
                
                Image(systemName: "flame.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(
                        streak > 0 && hasLoggedToday ?
                        LinearGradient(colors: [.orange, .red], startPoint: .bottom, endPoint: .top) :
                        LinearGradient(colors: [.gray.opacity(0.5), .gray], startPoint: .bottom, endPoint: .top)
                    )
            }
            
            // Streak count
            Text("\(streak)")
                .font(.brandTitle(size: 56))
                .foregroundColor(streak > 0 && hasLoggedToday ? .primary : .secondary)
            
            Text("Day Streak")
                .font(.brandHeading(size: 17))
                .foregroundColor(.secondary)
            
            // Status message
            if hasLoggedToday {
                Label("You've logged today!", systemImage: "checkmark.circle.fill")
                    .scaledFont(size: 14, weight: .medium)
                    .foregroundColor(.green)
            } else if streak > 0 {
                Label("Log today to keep your streak!", systemImage: "exclamationmark.triangle.fill")
                    .scaledFont(size: 14, weight: .medium)
                    .foregroundColor(.orange)
            }
        }
        .padding(.vertical, 16)
    }
    
    // MARK: - Calendar Section
    private var calendarSection: some View {
        VStack(spacing: 16) {
            // Month navigation
            HStack {
                Button {
                    withAnimation(.snappy) {
                        displayedMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.brandColor)
                        .frame(width: 44, height: 44)
                }
                
                Spacer()
                
                Text(displayedMonth, format: .dateTime.month(.wide).year())
                    .scaledFont(size: 17, weight: .semibold)
                
                Spacer()
                
                Button {
                    withAnimation(.snappy) {
                        displayedMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.brandColor)
                        .frame(width: 44, height: 44)
                }
                .disabled(calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month))
                .opacity(calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month) ? 0.3 : 1)
            }
            
            // Day headers
            let daySymbols = calendar.veryShortWeekdaySymbols
            HStack(spacing: 0) {
                ForEach(daySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            
            // Calendar grid
            let days = calendar.monthGrid(for: displayedMonth)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 8) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, date in
                    if let date = date {
                        CalendarDayCell(
                            date: date,
                            isWorkoutDay: workoutDates.contains(calendar.startOfDay(for: date)),
                            isToday: calendar.isDateInToday(date),
                            isCurrentMonth: calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month)
                        )
                    } else {
                        Color.clear
                            .frame(height: 40)
                    }
                }
            }
        }
        .padding(16)
        .appCard()
    }
    
    // MARK: - Stats Section
    private var statsSection: some View {
        let thisMonth = workoutDates.filter { calendar.isDate($0, equalTo: Date(), toGranularity: .month) }.count
        let lastMonth = workoutDates.filter {
            guard let lastMonthDate = calendar.date(byAdding: .month, value: -1, to: Date()) else { return false }
            return calendar.isDate($0, equalTo: lastMonthDate, toGranularity: .month)
        }.count
        let totalWorkouts = workoutDates.count
        
        return HStack(spacing: 12) {
            StatBox(value: "\(thisMonth)", label: "This Month", color: .brandColor)
            StatBox(value: "\(lastMonth)", label: "Last Month", color: .secondary)
            StatBox(value: "\(totalWorkouts)", label: "Total", color: .green)
        }
    }
    
    // Generate days for the displayed month
}

// MARK: - Calendar Day Cell
struct CalendarDayCell: View {
    let date: Date
    let isWorkoutDay: Bool
    let isToday: Bool
    let isCurrentMonth: Bool
    
    private let calendar = Calendar.current
    
    var body: some View {
        ZStack {
            // Background for workout days
            if isWorkoutDay {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.orange.opacity(0.8), Color.red.opacity(0.8)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 36, height: 36)
            }
            
            // Today indicator
            if isToday && !isWorkoutDay {
                Circle()
                    .strokeBorder(Color.brandColor, lineWidth: 2)
                    .frame(width: 36, height: 36)
            }
            
            Text("\(calendar.component(.day, from: date))")
                .scaledFont(size: 15, weight: isToday ? .bold : .medium)
                .foregroundColor(
                    isWorkoutDay ? .white :
                    isToday ? .brandColor :
                    isCurrentMonth ? .primary : .secondary.opacity(0.5)
                )
        }
        .frame(height: 40)
    }
}

// MARK: - Stat Box
struct StatBox: View {
    let value: String
    let label: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .scaledFont(size: 24, weight: .bold, design: .rounded)
                .foregroundColor(color)
            
            Text(label)
                .scaledFont(size: 11, weight: .medium)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .appCard(cornerRadius: 12)
    }
}
