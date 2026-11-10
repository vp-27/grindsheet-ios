//
//  GrindSheet_SwiftTests.swift
//  GrindSheet_SwiftTests
//
//  Created by Vandan Patel on 11/21/25.
//

import Foundation
import Testing
@testable import GrindSheet_Swift

@MainActor
struct GrindSheet_SwiftTests {
    @Test func convertsWeightUnitsWithoutChangingStoredPounds() {
        let storedPounds = 185.0
        let kilograms = WeightUnit.kg.fromLbs(storedPounds)

        #expect(abs(WeightUnit.kg.toLbs(kilograms) - storedPounds) < 0.00001)
        #expect(WeightUnit.lbs.fromLbs(storedPounds) == storedPounds)
        #expect(WeightUnit.formatValue(225) == "225")
    }

    @Test func parsesACommonWorkoutNote() {
        let entry = WorkoutTextParser.parseLine("Bench Press 185x5")

        #expect(entry != nil)
        #expect(entry?.weight == 185)
        #expect(entry?.reps == 5)
    }

    @Test func workoutSuggestionsRequireRepeatedWorkoutsAndRecentContext() {
        let press = UUID()
        let row = UUID()
        let curl = UUID()
        let history = makeHistory([
            (press, 0), (row, 5), (press, 10), (row, 15),
            (press, 180), (curl, 185), (press, 190), (curl, 195),
            (press, 360), (row, 365),
            (press, 540)
        ])

        #expect(history.mostLogged == [press, row, curl])
        #expect(history.suggestions(at: date(minute: 541))?.after == press)
        #expect(history.suggestions(at: date(minute: 541))?.followers == [row])
        #expect(history.suggestions(at: date(minute: 661)) == nil)
    }

    @Test func workoutSuggestionsIgnoreAmbiguousImportOrder() {
        let press = UUID()
        let row = UUID()
        let curl = UUID()
        let history = makeHistory([
            (press, 0), (row, 5), (curl, 5),
            (press, 180), (row, 185), (curl, 185),
            (press, 360)
        ])

        #expect(history.suggestions(at: date(minute: 361)) == nil)
    }

    @Test func recommendationsBlendNextExerciseLifetimeAndRecentFrequency() {
        let press = UUID()
        let row = UUID()
        let favorite = UUID()
        let oldStandby = UUID()
        let rising = UUID()
        let unlogged = UUID()
        let now = 40_000
        let history = makeHistory([
            (press, 0), (row, 5), (press, 180), (row, 185),
            (favorite, 360), (favorite, 365), (favorite, 370), (favorite, 375), (favorite, 380),
            (oldStandby, 540), (oldStandby, 545), (oldStandby, 550), (oldStandby, 555),
            (rising, now - 300), (rising, now - 180), (rising, now - 70), (press, now - 10)
        ])

        let all = [press, favorite, rising, unlogged, oldStandby, row]
        #expect(history.recommendations(from: all, at: date(minute: now)) == [row, favorite, rising, oldStandby])
        #expect(history.recommendations(from: [favorite, rising, unlogged], at: date(minute: now)) == [favorite, rising, unlogged])
    }

    @Test func weightChartSnapsToRecordedDaysAndUsesSelectionForChange() {
        let first = ProgressChartDataPoint(date: date(minute: 0), weight: 100)
        let middle = ProgressChartDataPoint(date: date(minute: 10), weight: 110)
        let last = ProgressChartDataPoint(date: date(minute: 20), weight: 125)
        let points = [first, middle, last]

        let selection = ProgressChartDataPoint.closest(to: date(minute: 12), in: points)
        #expect(selection == middle)
        #expect(ProgressChartDataPoint.closest(to: date(minute: -1), in: points) == first)
        #expect(ProgressChartDataPoint.closest(to: date(minute: 99), in: points) == last)
        #expect(ProgressChartDataPoint.closest(to: date(minute: 5), in: points) == first)
        #expect(ProgressChartDataPoint.change(in: points, through: selection) == 10)
        #expect(ProgressChartDataPoint.change(in: points, through: nil) == 25)
        #expect(ProgressChartDataPoint.change(in: [first], through: nil) == nil)
        #expect(ProgressChartDataPoint.change(in: [.init(date: first.date, weight: 0), last], through: nil) == nil)
    }

    @Test func aNewLiftWidensAnEmptyRangeWithoutShorteningTheCurrentRange() {
        typealias Range = AppViewModel.Timeframe
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let recent = calendar.date(byAdding: .day, value: -7, to: now)!
        let lastMonth = calendar.date(byAdding: .day, value: -21, to: now)!
        let older = calendar.date(byAdding: .day, value: -60, to: now)!

        #expect(Range.twoWeeks.widened(toInclude: recent, now: now, calendar: calendar) == .twoWeeks)
        #expect(Range.twoWeeks.widened(toInclude: lastMonth, now: now, calendar: calendar) == .oneMonth)
        #expect(Range.twoWeeks.widened(toInclude: older, now: now, calendar: calendar) == .all)
        #expect(Range.oneMonth.widened(toInclude: recent, now: now, calendar: calendar) == .oneMonth)
        #expect(Range.oneMonth.widened(toInclude: older, now: now, calendar: calendar) == .all)
        #expect(Range.all.widened(toInclude: recent, now: now, calendar: calendar) == .all)
        #expect(Range.twoWeeks.widened(toInclude: nil, now: now, calendar: calendar) == .twoWeeks)
    }

    private func makeHistory(_ entries: [(exercise: UUID, minute: Int)]) -> WorkoutExerciseHistory {
        let user = UUID()
        let logs = entries.reversed().map { entry in
            ExerciseLog(id: UUID(), userId: user, exerciseId: entry.exercise, weight: 100,
                        timestamp: date(minute: entry.minute), note: nil, weightUnit: nil)
        }
        return WorkoutExerciseHistory(logsByExercise: Dictionary(grouping: logs, by: \.exerciseId))
    }

    private func date(minute: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(minute * 60))
    }
}
