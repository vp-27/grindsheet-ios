import SwiftUI
import Charts

// MARK: - Strength

/// "Am I getting stronger?" for everything or one category: the median change across lifts,
/// each measured against its own starting point.
struct StrengthLensView: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    
    /// `nil` = every lift.
    let categoryId: UUID?
    let color: Color
    @Binding var timeframe: AppViewModel.Timeframe
    
    @State private var trend: StrengthTrend = .empty
    @State private var selection: Date?
    @State private var renderedKey: Key?
    @State private var showBreakdown = false
    /// Once the user picks a range, stop adapting it for them (until the category changes).
    @State private var userChoseRange = false
    
    private struct Key: Equatable {
        let categoryId: UUID?
        var timeframe: AppViewModel.Timeframe
        let revision: Int
    }
    
    private var key: Key { Key(categoryId: categoryId, timeframe: timeframe, revision: appViewModel.dataRevision) }
    
    private var shown: StrengthTrend.Point? {
        trend.closestPoint(to: selection) ?? trend.latest
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                readout
                Spacer(minLength: 8)
                TimeframePicker(selection: Binding(
                    get: { timeframe },
                    set: { timeframe = $0; userChoseRange = true }
                ))
                .frame(width: 130)
            }
            
            if trend.points.count >= 2 {
                chart
                footer
            } else {
                Text("Log a few sessions of the same lifts to see how your strength is trending.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 110, alignment: .leading)
            }
        }
        .padding(.horizontal, 4)
        .onChange(of: key, initial: true) { _, newKey in refresh(newKey) }
        .sheet(isPresented: $showBreakdown) {
            StrengthBreakdownSheet(trend: trend, timeframe: timeframe)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
    
    private var readout: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let point = shown, trend.points.count >= 2 {
                Text(point.averageChange.signedPercentage)
                    .font(.largeTitle.weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(point.averageChange == 0 ? Color.secondary : point.averageChange > 0 ? .positiveGain : .negativeGain)
                    .accessibilityLabel("\(point.averageChange.signedPercentage) average change")
                
                Text(selection == nil
                     ? "Average change across lifts"
                     : point.date.formatted(.dateTime.weekday(.abbreviated).month().day()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Strength")
                    .font(.title3.weight(.semibold))
            }
        }
        .animation(.snappy(duration: 0.2), value: shown?.date)
    }
    
    private var chart: some View {
        Chart {
            YearMarkers(dates: trend.points.map(\.date))
            
            RuleMark(y: .value("Start", 0))
                .foregroundStyle(.secondary.opacity(0.45))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            
            ForEach(trend.points) { point in
                LineMark(x: .value("Date", point.date), y: .value("Change", point.averageChange))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                
                PointMark(x: .value("Date", point.date), y: .value("Change", point.averageChange))
                    .foregroundStyle(color)
                    .symbolSize(22)
            }
            
            if let selected = trend.closestPoint(to: selection), selection != nil {
                RuleMark(x: .value("Selected", selected.date))
                    .foregroundStyle(.secondary.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                PointMark(x: .value("Date", selected.date), y: .value("Change", selected.averageChange))
                    .foregroundStyle(color)
                    .symbolSize(90)
            }
        }
        .chartXScale(range: .plotDimension(padding: 5))
        .chartYScale(domain: .automatic(includesZero: true), range: .plotDimension(padding: 5))
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let change = value.as(Double.self) {
                        Text("\(change, format: .number.precision(.fractionLength(0)))%")
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                if let date = value.as(Date.self) {
                    AxisValueLabel { Text(date.chartAxisLabel()) }
                }
            }
        }
        .chartXSelection(value: $selection)
        .frame(height: 172)
        .accessibilityLabel("Average strength change across lifts")
    }
    
    /// What the line means in plain counts. Follows the finger while scrubbing.
    private var footer: some View {
        let point = shown
        let scrubbing = selection != nil
        
        return HStack(spacing: 18) {
            if let point {
                Button {
                    Haptics.tap()
                    showBreakdown = true
                } label: {
                    HStack(spacing: 6) {
                        Label("\(point.liftsUp) of \(point.liftsCompared) lifts up", systemImage: "arrow.up.right")
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(point.liftsUp * 2 >= point.liftsCompared ? Color.positiveGain : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows every lift and how it has changed")
                
                Label("\(point.recordsToDate) \(point.recordsToDate == 1 ? "PR" : "PRs")\(scrubbing ? " so far" : "")", systemImage: "trophy.fill")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .font(.subheadline.weight(.semibold))
        .monospacedDigit()
        .contentTransition(.numericText())
        .animation(.snappy(duration: 0.2), value: point?.date)
        .accessibilityElement(children: .combine)
    }
    
    private func refresh(_ newKey: Key) {
        guard newKey != renderedKey else { return }
        
        // A different category starts fresh: adapt again. Same category: adapt as data arrives
        // (on app open the logs load after this view appears) until the user picks a range.
        if renderedKey?.categoryId != newKey.categoryId || renderedKey == nil { userChoseRange = false }
        
        let result = appViewModel.adaptiveStrengthTrend(
            categoryId: newKey.categoryId,
            timeframe: newKey.timeframe,
            adapt: !userChoseRange
        )
        
        trend = result.trend
        selection = nil
        renderedKey = Key(categoryId: newKey.categoryId, timeframe: result.timeframe, revision: newKey.revision)
        if timeframe != result.timeframe { timeframe = result.timeframe }
    }
}

// MARK: - Which lifts?

/// Every lift behind the strength number: where it started, where it is, and how much it moved.
struct StrengthBreakdownSheet: View {
    @EnvironmentObject private var appViewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss
    
    let trend: StrengthTrend
    let timeframe: AppViewModel.Timeframe
    
    private var up: [StrengthTrend.LiftChange] { trend.lifts.filter { $0.change > 0.05 } }
    private var same: [StrengthTrend.LiftChange] { trend.lifts.filter { abs($0.change) <= 0.05 } }
    private var down: [StrengthTrend.LiftChange] { trend.lifts.filter { $0.change < -0.05 } }
    
    private var baselineNote: String {
        timeframe == .all
            ? "Each lift is compared with the first weight you logged for it."
            : "Each lift is compared with where it stood at the start of the range."
    }
    
    var body: some View {
        NavigationStack {
            List {
                section("Up", lifts: up, tint: .positiveGain)
                section("Same weight", lifts: same, tint: .secondary)
                section("Down", lifts: down, tint: .negativeGain)
                
                Section {
                    EmptyView()
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(baselineNote)
                        if trend.uncountedLifts > 0 {
                            Text("\(trend.uncountedLifts) \(trend.uncountedLifts == 1 ? "lift isn't" : "lifts aren't") counted yet: logged only once, or not trained in this range.")
                        }
                    }
                }
            }
            .navigationTitle("Lift changes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }
    
    @ViewBuilder
    private func section(_ title: String, lifts: [StrengthTrend.LiftChange], tint: Color) -> some View {
        if !lifts.isEmpty {
            Section("\(title) · \(lifts.count)") {
                ForEach(lifts) { lift in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lift.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(appViewModel.categoryTextColor(forExerciseId: lift.id))
                            Text("\(appViewModel.weightUnit.format(lift.startWeight)) → \(appViewModel.weightUnit.display(lift.currentWeight))")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Spacer()
                        Text(lift.change.signedPercentage)
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(tint)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
