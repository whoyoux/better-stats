import Testing
@testable import BetterStatsCore

@Suite struct HistoryTests {
    @Test func startsEmpty() {
        #expect(History(capacity: 3).values.isEmpty)
    }

    @Test func keepsOrderBeforeItIsFull() {
        var history = History(capacity: 3)
        history.append(1)
        history.append(2)
        #expect(history.values == [1, 2])
    }

    @Test func dropsTheOldestValueWhenFull() {
        var history = History(capacity: 3)
        for value in 1...8 { history.append(Double(value)) }
        #expect(history.values == [6, 7, 8])
    }
}
