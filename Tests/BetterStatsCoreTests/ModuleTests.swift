import Testing
@testable import BetterStatsCore

@Suite struct ModuleTests {
    @Test func defaultOrder() {
        #expect(Module.allCases == [.cpu, .gpu, .ram, .ssd, .network, .temperature, .power, .battery])
    }

    @Test func firstLaunchShowsTheCoreModules() {
        #expect(Module.shownByDefault == [.cpu, .gpu, .ram, .ssd])
    }

    /// The raw values are saved in the user's preferences and menu bar positions, so they must never change.
    @Test func savedNamesStayTheSame() {
        #expect(Module.allCases.map(\.rawValue) == ["cpu", "gpu", "ram", "ssd", "network", "temperature", "power", "battery"])
    }
}
