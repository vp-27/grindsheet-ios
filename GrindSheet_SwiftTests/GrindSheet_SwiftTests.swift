import Testing
@testable import GrindSheet_Swift

struct GrindSheet_SwiftTests {
    @Test func convertsWeightUnitsWithoutChangingStoredPounds() {
        let storedPounds = 185.0
        let kilograms = WeightUnit.kg.fromLbs(storedPounds)

        #expect(abs(WeightUnit.kg.toLbs(kilograms) - storedPounds) < 0.00001)
        #expect(WeightUnit.lbs.fromLbs(storedPounds) == storedPounds)
        #expect(WeightUnit.lbs.formatValue(225) == "225")
    }

    @Test func parsesACommonWorkoutNote() {
        let entry = WorkoutTextParser.parseLine("Bench Press 185x5")

        #expect(entry != nil)
        #expect(entry?.weight == 185)
        #expect(entry?.reps == 5)
    }
}
