import CoreGraphics
import Foundation
import Testing
@testable import BetterStatsCore

@Suite struct PanelPlacementTests {
    let screen = CGRect(x: 0, y: 88, width: 1680, height: 932)
    let size = CGSize(width: 260, height: 300)

    private func frame(itemAt x: CGFloat, on screen: CGRect? = nil) -> CGRect {
        PanelPlacement.frame(of: size, under: CGRect(x: x, y: 1020, width: 50, height: 30), on: screen ?? self.screen)
    }

    @Test func centredUnderTheItem() {
        #expect(frame(itemAt: 800) == CGRect(x: 695, y: 714, width: 260, height: 300))
    }

    @Test func staysOnScreenAtBothEdges() {
        #expect(frame(itemAt: 1640).maxX == 1672)
        #expect(frame(itemAt: 0).minX == 8)
    }

    @Test func usesTheEdgesOfASecondDisplay() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1050)
        #expect(frame(itemAt: -40, on: left).maxX == -8)
        #expect(frame(itemAt: -1910, on: left).minX == -1912)
    }

    /// The panel grows downwards when rows are added.
    @Test func topEdgeDoesNotDependOnTheHeight() {
        let item = CGRect(x: 800, y: 1020, width: 50, height: 30)
        let tall = PanelPlacement.frame(of: CGSize(width: 260, height: 500), under: item, on: screen)
        #expect(tall.maxY == frame(itemAt: 800).maxY)
    }
}

@Suite struct ReadingsTests {
    var readings = Readings(temperatureUnit: .celsius)

    @Test func everythingIsMissingAtFirst() {
        for module in Module.allCases {
            switch readings.text(for: module) {
            case .value(let value): #expect(value == Format.missing)
            case .rates(let down, let up): #expect(down == Format.missing && up == Format.missing)
            }
        }
    }

    @Test mutating func keepsThePastForTheChart() {
        for power in [6.0, 8, 7] { readings.power = PowerReading(system: power, adapter: nil) }
        readings.power = nil
        #expect(readings.panel(for: .power).chart == .lines([[6, 8, 7]], scale: 10))
        #expect(readings.text(for: .power) == .value(Format.missing))
    }

    @Test mutating func scaleFollowsTheHighestOfBothLines() {
        readings.network = NetworkActivity(interface: "en0", download: 1_000_000, upload: 2_000_000)
        guard case .lines(let lines, let scale) = readings.panel(for: .network).chart else { return #expect(Bool(false)) }
        #expect(lines == [[1_000_000], [2_000_000]])
        #expect(abs(scale - 2_200_000) < 1)
    }

    @Test mutating func aHiddenModuleForgetsThePast() {
        readings.power = PowerReading(system: 6, adapter: nil)
        readings.clear(.power)
        #expect(readings.panel(for: .power).chart == .lines([[]], scale: 10))
    }
}
