import XCTest
@testable import stopwatch

@MainActor
final class SportTrackerModelTests: XCTestCase {
    private func makeModel() -> SportTrackerModel {
        SportTrackerModel(
            persistenceEnabled: false,
            notificationSchedulingEnabled: false
        )
    }

    func testIncrementUpdatesCounterAndStartsBothTimers() {
        let model = makeModel()
        let now = Date(timeIntervalSince1970: 1_000)

        model.incrementCounter(for: 10, at: now)

        XCTAssertEqual(model.rightNumbers[9], 1)
        XCTAssertEqual(model.timerStartDate, now)
        XCTAssertEqual(model.independentTimerStartDate, now)
    }

    func testIndependentTimerStartsOnlyOnce() {
        let model = makeModel()
        let firstDate = Date(timeIntervalSince1970: 1_000)
        let secondDate = firstDate.addingTimeInterval(5)

        model.incrementCounter(for: 10, at: firstDate)
        model.incrementCounter(for: 11, at: secondDate)

        XCTAssertEqual(model.timerStartDate, secondDate)
        XCTAssertEqual(model.independentTimerStartDate, firstDate)
    }

    func testTappableCellIgnoresSecondTapDuringCooldown() {
        let model = makeModel()
        let firstDate = Date(timeIntervalSince1970: 1_000)

        model.incrementCounter(for: 10, at: firstDate)
        model.incrementCounter(for: 10, at: firstDate.addingTimeInterval(0.5))
        model.incrementCounter(for: 10, at: firstDate.addingTimeInterval(1))

        XCTAssertEqual(model.rightNumbers[9], 2)
    }

    func testDecrementStopsAtZero() {
        let model = makeModel()

        model.decrementCounter(for: 10)
        model.incrementCounter(for: 10)
        model.decrementCounter(for: 10)
        model.decrementCounter(for: 10)

        XCTAssertEqual(model.rightNumbers[9], 0)
    }

    func testInvalidCellNumbersAreIgnored() {
        let model = makeModel()

        model.incrementCounter(for: 0)
        model.incrementCounter(for: 49)
        model.decrementCounter(for: 0)
        model.decrementCounter(for: 49)

        XCTAssertEqual(model.rightNumbers, Array(repeating: 0, count: 48))
        XCTAssertNil(model.timerStartDate)
    }

    func testSoundIntervalCannotGoBelowOneMinute() {
        let model = makeModel()

        model.decrementSoundInterval()
        model.decrementSoundInterval()

        XCTAssertEqual(model.soundIntervalMinutes, 1)
    }

    func testDatedCellsToggleAndAdvanceOnTheNextCalendarDay() throws {
        let model = makeModel()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 2_000))
        let nextDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: day))
        let beforeMidnight = nextDay.addingTimeInterval(-1)

        XCTAssertEqual(model.datedLabelStatus(in: 25, on: day), .today)
        model.toggleDatedLabel(in: 29, at: day)
        XCTAssertNil(model.datedState[.fiveL29])

        model.toggleDatedLabel(in: 25, at: beforeMidnight)
        XCTAssertEqual(model.datedState[.fiveL25], beforeMidnight)
        XCTAssertEqual(model.datedLabelStatus(in: 25, on: beforeMidnight), .markedToday)
        XCTAssertEqual(model.datedLabelStatus(in: 29, on: beforeMidnight), .unmarked)

        model.toggleDatedLabel(in: 25, at: beforeMidnight)
        XCTAssertNil(model.datedState[.fiveL25])
        XCTAssertEqual(model.datedLabelStatus(in: 25, on: beforeMidnight), .today)
        model.toggleDatedLabel(in: 25, at: beforeMidnight)

        XCTAssertEqual(model.datedLabelStatus(in: 25, on: nextDay), .past)
        XCTAssertEqual(model.datedLabelStatus(in: 29, on: nextDay), .today)
        model.toggleDatedLabel(in: 25, at: nextDay)
        XCTAssertEqual(model.datedState[.fiveL25], beforeMidnight)

        model.toggleDatedLabel(in: 29, at: nextDay)
        let thirdDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: nextDay))
        XCTAssertEqual(model.datedLabelStatus(in: 25, on: thirdDay), .past)
        XCTAssertEqual(model.datedLabelStatus(in: 29, on: thirdDay), .past)
    }

    func testLegacySameDayMarksKeepCell29ActiveAndCell26Inactive() throws {
        let calendar = Calendar.current
        let savedDate = Date(timeIntervalSince1970: 2_000)
        let today = try XCTUnwrap(calendar.date(byAdding: .day, value: 3, to: savedDate))
        var state = SportTrackerDatedState()
        state[.fiveL25] = savedDate
        state[.fiveL29] = savedDate
        let model = SportTrackerModel(
            persistenceEnabled: false,
            notificationSchedulingEnabled: false,
            initialDatedState: state
        )

        XCTAssertEqual(model.datedLabelStatus(in: 25, on: today), .past)
        XCTAssertEqual(model.datedLabelStatus(in: 29, on: today), .today)
        XCTAssertEqual(model.datedLabelStatus(in: 26, on: today), .unmarked)
        model.toggleDatedLabel(in: 26, at: today)
        XCTAssertEqual(model.datedState, state)

        model.toggleDatedLabel(in: 29, at: today)
        XCTAssertEqual(model.datedLabelStatus(in: 29, on: today), .markedToday)
        XCTAssertEqual(model.datedState[.fiveL29], today)
        model.toggleDatedLabel(in: 29, at: today)
        XCTAssertEqual(model.datedLabelStatus(in: 29, on: today), .today)
        XCTAssertEqual(model.datedLabelStatus(in: 26, on: today), .unmarked)
    }

    func testResetAllPreservesDatedCellsButClearsWorkoutState() {
        let model = makeModel()
        let date = Date(timeIntervalSince1970: 2_000)
        model.toggleDatedLabel(in: 25, at: date)
        model.incrementCounter(for: 10, at: date)

        model.resetAll()

        XCTAssertEqual(model.datedState[.fiveL25], date)
        XCTAssertEqual(model.rightNumbers[9], 0)
        XCTAssertNil(model.timerStartDate)
        XCTAssertNil(model.independentTimerStartDate)
        XCTAssertEqual(model.soundIntervalMinutes, 2)
    }

    func testResetDatedLabelsClearsDates() {
        let model = makeModel()
        model.toggleDatedLabel(in: 25, at: Date(timeIntervalSince1970: 2_000))

        model.resetDatedLabels()

        XCTAssertNil(model.datedState[.fiveL25])
        XCTAssertEqual(model.datedLabelStatus(in: 25, on: Date()), .today)
    }

    func testDatedStateCodableRoundTrip() throws {
        var state = SportTrackerDatedState()
        let firstDate = Date(timeIntervalSince1970: 2_000)
        let secondDate = Date(timeIntervalSince1970: 3_000)
        state[.fiveL25] = firstDate
        state[.sixH32] = secondDate

        let encoded = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(SportTrackerDatedState.self, from: encoded)

        XCTAssertEqual(decoded[.fiveL25], firstDate)
        XCTAssertEqual(decoded[.sixH32], secondDate)
        XCTAssertNil(decoded[.fiveH26])
    }
}
