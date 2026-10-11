import SwiftUI

// MARK: - Activity Detail Sheet
struct ActivityDetailSheet: View {
    @ObservedObject var healthViewModel: HealthViewModel
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Background
                Color(UIColor.systemBackground).ignoresSafeArea()
                
                // Ambient Glowing Orbs
                GeometryReader { geo in
                    Circle()
                        .fill(Color.ringMove.opacity(0.25))
                        .frame(width: geo.size.width * 0.8, height: geo.size.width * 0.8)
                        .blur(radius: 60)
                        .offset(x: -geo.size.width * 0.2, y: -geo.size.height * 0.1)
                    
                    Circle()
                        .fill(Color.activityGreen.opacity(0.25))
                        .frame(width: geo.size.width * 0.7, height: geo.size.width * 0.7)
                        .blur(radius: 60)
                        .offset(x: geo.size.width * 0.3, y: geo.size.height * 0.2)
                    
                    Circle()
                        .fill(Color.ringStand.opacity(0.25))
                        .frame(width: geo.size.width * 0.6, height: geo.size.width * 0.6)
                        .blur(radius: 60)
                        .offset(x: -geo.size.width * 0.1, y: geo.size.height * 0.4)
                }
                .ignoresSafeArea()
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 32) {
                        // Hero Rings Section
                        VStack(spacing: 30) {
                            ActivityRingsView(
                                data: healthViewModel.activityRings,
                                size: 180,
                                lineWidth: 22,
                                showLabels: true
                            )
                            .shadow(color: .black.opacity(0.15), radius: 20, x: 0, y: 10)
                            
                            // Compact ring stats
                            HStack(spacing: 20) {
                                ringStatHero(icon: "flame.fill", color: Color.ringMove, value: "\(Int(healthViewModel.activityRings.moveCalories))", goal: "\(Int(healthViewModel.activityRings.moveGoal))", label: "MOVE")
                                
                                Divider()
                                    .frame(height: 40)
                                
                                ringStatHero(icon: "figure.run", color: Color.activityGreen, value: "\(Int(healthViewModel.activityRings.exerciseMinutes))", goal: "\(Int(healthViewModel.activityRings.exerciseGoal))", label: "EXERCISE")
                                
                                Divider()
                                    .frame(height: 40)
                                
                                ringStatHero(icon: "figure.stand", color: Color.ringStand, value: "\(Int(healthViewModel.activityRings.standHours))", goal: "\(Int(healthViewModel.activityRings.standGoal))", label: "STAND")
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 18)
                            .appCard(cornerRadius: Radius.xl)
                        }
                        .padding(.top, 24)
                        
                        // Premium Health Metrics Grid
                        let columns = [
                            GridItem(.flexible(), spacing: 16),
                            GridItem(.flexible(), spacing: 16)
                        ]
                        
                        LazyVGrid(columns: columns, spacing: 16) {
                            if healthViewModel.todayMetrics.steps > 0 {
                                PremiumMetricCard(type: .steps, value: healthViewModel.todayMetrics.steps)
                            }
                            
                            if healthViewModel.todayMetrics.heartRate > 0 {
                                PremiumMetricCard(
                                    type: .heartRate,
                                    value: healthViewModel.todayMetrics.heartRate,
                                    subtitle: healthViewModel.todayMetrics.restingHeartRate > 0 ?
                                        "Resting: \(Int(healthViewModel.todayMetrics.restingHeartRate))" : nil
                                )
                            }
                            
                            if healthViewModel.todayMetrics.sleepHours > 0 {
                                PremiumMetricCard(type: .sleep, value: healthViewModel.todayMetrics.sleepHours)
                            }
                            
                            if healthViewModel.todayMetrics.distance > 0 {
                                PremiumMetricCard(type: .distance, value: healthViewModel.todayMetrics.distance)
                            }
                        }
                        
                        // Today's Workouts
                        if !healthViewModel.todayWorkouts.isEmpty {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("TODAY'S WORKOUTS")
                                    .scaledFont(size: 13, weight: .bold, design: .rounded)
                                    .foregroundColor(.secondary)
                                    .kerning(1.2)
                                    .padding(.leading, 8)
                                
                                VStack(spacing: 12) {
                                    ForEach(healthViewModel.todayWorkouts) { workout in
                                        PremiumWorkoutRow(workout: workout)
                                    }
                                }
                            }
                            .padding(.top, 8)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 60)
                }
            }
            .navigationTitle("Today's Activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
    }
    
    private func ringStatHero(icon: String, color: Color, value: String, goal: String, label: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(color)
            
            VStack(spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .scaledFont(size: 22, weight: .bold, design: .rounded)
                        .foregroundColor(.primary)
                    Text("/\(goal)")
                        .scaledFont(size: 12, weight: .semibold, design: .rounded)
                        .foregroundColor(.secondary)
                }
                
                Text(label)
                    .scaledFont(size: 10, weight: .bold, design: .rounded)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Premium Metric Card
struct PremiumMetricCard: View {
    let type: HealthMetricType
    let value: Double
    var subtitle: String? = nil
    
    var formattedValue: String { type.displayValue(value) }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: type.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: type.color))
                
                Spacer()
                
                Text(type.rawValue.uppercased())
                    .scaledFont(size: 10, weight: .bold, design: .rounded)
                    .foregroundColor(.secondary)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(formattedValue)
                        .scaledFont(size: 28, weight: .bold, design: .rounded)
                        .foregroundColor(.primary)
                    
                    if type != .sleep {
                        Text(type.unit)
                            .scaledFont(size: 14, weight: .semibold, design: .rounded)
                            .foregroundColor(.secondary)
                    }
                }
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundColor(Color(hex: type.color).opacity(0.9))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(cornerRadius: Radius.lg, tint: type.tint)
    }
}

// MARK: - Premium Workout Row
struct PremiumWorkoutRow: View {
    let workout: WorkoutSummary
    
    var body: some View {
        HStack(spacing: 16) {
            // Icon
            ZStack {
                Circle()
                    .fill(Color.activityGreen.opacity(0.2))
                    .frame(width: 52, height: 52)
                
                Image(systemName: workout.activityIcon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(Color.activityGreen)
            }
            
            // Info
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.activityName)
                    .scaledFont(size: 17, weight: .bold, design: .rounded)
                    .foregroundColor(.primary)
                
                Text(workout.startDate, format: .dateTime.hour().minute())
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Stats
            VStack(alignment: .trailing, spacing: 4) {
                Text(workout.durationFormatted)
                    .scaledFont(size: 18, weight: .bold, design: .rounded)
                    .foregroundColor(.primary)
                
                Text("\(Int(workout.calories)) kcal")
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundColor(Color.ringMove.opacity(0.9))
            }
        }
        .padding(16)
        .appCard(cornerRadius: Radius.lg)
    }
}
