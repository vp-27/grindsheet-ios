import SwiftUI

/// Training Load in full: where you are, what to do about it, and how it's counted.
/// Shown as a sheet from the Home toolbar: a quick look you open and dismiss, not a place you navigate to.
struct TrainingLoadDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appViewModel: AppViewModel
    @EnvironmentObject private var healthViewModel: HealthViewModel

    let data: TrainingLoadData

    private var advice: TrainingLoadData.Advice { data.advice }
    private var hasHistory: Bool { data.dailyLoadHistory.contains { $0.totalLoad > 0 } }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                summaryCard
                if hasHistory {
                    card { TrainingLoadChart(history: data.dailyLoadHistory) }
                    comparisonCard
                    breakdownCard
                }
                if !healthViewModel.isAuthorized && healthViewModel.isHealthDataAvailable {
                    connectCard
                }
                methodCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .appBackground()
        .navigationTitle("Training Load")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
                    .fontWeight(.semibold)
            }
        }
    }

    // MARK: - Cards

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .appCard(cornerRadius: Radius.xl)
    }

    private var summaryCard: some View {
        card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(data.currentLoad.rounded(), format: .number.precision(.fractionLength(0)))
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .monospacedDigit()

                    VStack(alignment: .leading, spacing: 2) {
                        Label(data.loadLevel.title, systemImage: data.trend.icon)
                            .font(.headline)
                            .foregroundStyle(hasHistory ? data.loadLevel.color : .secondary)
                        Text("Last 7 days")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                BandMeter(current: data.loadLevel, hasValue: hasHistory)

                VStack(alignment: .leading, spacing: 4) {
                    Text(advice.headline)
                        .font(.title3.weight(.semibold))
                    Text(advice.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var comparisonCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                Text("This week vs. usual")
                    .font(.headline)

                if let ratio = data.versusUsual {
                    let delta = Int(((ratio - 1) * 100).rounded())
                    let scale = max(data.sevenDayLoad, data.twentyEightDayLoad, 1)

                    VStack(spacing: 8) {
                        comparisonBar("This week", value: data.sevenDayLoad, scale: scale, color: data.loadLevel.color)
                        comparisonBar("Usual week", value: data.twentyEightDayLoad, scale: scale, color: .secondary.opacity(0.5))
                    }

                    Text(delta == 0
                         ? "About the same as your usual week."
                         : "\(abs(delta))% \(delta > 0 ? "above" : "below") your usual week, the average of the three weeks before.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Your usual week appears after a few weeks of training.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func comparisonBar(_ title: String, value: Double, scale: Double, color: Color) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 78, alignment: .leading)

            GeometryReader { proxy in
                Capsule()
                    .fill(color)
                    .frame(width: max(8, proxy.size.width * value / scale))
            }
            .frame(height: 12)

            Text(value.rounded(), format: .number.precision(.fractionLength(0)))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .frame(width: 34, alignment: .trailing)
        }
    }

    private var breakdownCard: some View {
        card {
            VStack(alignment: .leading, spacing: 14) {
                Text("Where it comes from")
                    .font(.headline)

                breakdownRow(
                    "Strength", systemImage: "dumbbell.fill", color: .brandColor,
                    lines: [
                        "\(data.strengthSessions) \(data.strengthSessions == 1 ? "day" : "days") with lifting logs",
                        "\(data.exercisesLogged) \(data.exercisesLogged == 1 ? "log" : "logs") · \(appViewModel.weightUnit.display(data.totalVolume)) estimated volume"
                    ]
                )

                if data.weeklyWorkouts > 0 || data.strengthMinutes > 0 {
                    Divider()
                    breakdownRow(
                        "Apple Health", systemImage: "heart.fill", color: .healthWorkout,
                        lines: [
                            data.weeklyWorkouts > 0
                                ? "\(data.weeklyWorkouts) \(data.weeklyWorkouts == 1 ? "workout" : "workouts") · \(Int((data.weeklyMinutes - data.strengthMinutes).rounded())) min"
                                : nil,
                            data.strengthMinutes > 0 ? "\(Int(data.strengthMinutes.rounded())) min of watch strength training" : nil
                        ].compactMap { $0 }
                    )
                }
            }
        }
    }

    private func breakdownRow(_ title: String, systemImage: String, color: Color, lines: [String]) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(color.opacity(0.15), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var connectCard: some View {
        card {
            HStack(spacing: 12) {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add Apple Health")
                        .font(.subheadline.weight(.semibold))
                    Text("Include runs, rides and watch workouts in your load.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Connect") {
                    Task { await healthViewModel.requestAuthorization() }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var methodCard: some View {
        card {
            VStack(alignment: .leading, spacing: 10) {
                Text("How it's estimated")
                    .font(.headline)
                Text("Strength combines logged volume (weight × sets × reps, assuming 3 sets or 10 reps when missing), days trained, and exercise variety. Apple Health adds workout duration and estimated calories, and watch strength workouts fill in days without lifting logs.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("Score bands: " + TrainingLoadData.LoadLevel.allCases.map { "\($0.title) \($0.rangeLabel)" }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}

/// Five segments from Very Low to Very High, with the current level lit.
private struct BandMeter: View {
    let current: TrainingLoadData.LoadLevel
    let hasValue: Bool

    var body: some View {
        HStack(spacing: 4) {
            ForEach(TrainingLoadData.LoadLevel.allCases, id: \.self) { level in
                Capsule()
                    .fill(level.color.opacity(hasValue && level == current ? 1 : 0.22))
                    .frame(height: hasValue && level == current ? 10 : 6)
            }
        }
        .animation(.snappy, value: current)
        .accessibilityHidden(true)
    }
}
