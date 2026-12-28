import Darwin
import Testing
@testable import BetterStatsCore

@Suite struct ProcessListTests {
    @Test func readsTheOutputOfPs() {
        let rows = ProcessSampler.parsePs("  407  41.1\n83080   0.0\n garbage\n 1 2 3\n")
        #expect(rows.map(\.pid) == [407, 83080])
        #expect(rows.map(\.value) == [41.1, 0])
    }

    @Test func readsTheOutputOfTop() {
        let output = """
        Processes: 779 total, 4 running
        PhysMem: 15G used (2127M wired), 338M unused.

        PID    MEM
        407    471M
        83761  2G+
        640    1234K-
        99     0B
        12     N/A
        """
        #expect(ProcessSampler.parseTop(output) == [407: 471 << 20, 83761: 2 << 30, 640: 1234 << 10, 99: 0])
    }

    @Test func readsTheOwnerOfAGPUClient() {
        #expect(ProcessSampler.pid(fromCreator: "pid 407, WindowServer") == 407)
        #expect(ProcessSampler.pid(fromCreator: "WindowServer") == nil)
        #expect(ProcessSampler.pid(fromCreator: "pid , x") == nil)
    }

    @Test func helpersBelongToTheOuterApp() {
        let helper = ProcessUse(id: 1, path: "/Applications/A.app/Contents/Frameworks/A Helper.app/Contents/MacOS/A Helper", value: "")
        #expect(helper.appPath == "/Applications/A.app")
        #expect(helper.name == "A Helper")
        #expect(ProcessUse(id: 1, path: "/usr/libexec/logd", value: "").appPath == nil)
    }

    @Test(arguments: [(0.0, "0.0%"), (0.041, "4.1%"), (0.0996, "10%"), (0.41, "41%"), (1.12, "112%")])
    func share(fraction: Double, text: String) {
        #expect(Format.share(fraction) == text)
    }

    @Test func countersNeedTwoSamplesOfTheSameProcess() throws {
        let start = ContinuousClock.now
        var counters = ProcessCounters()
        let first = counters.rates(of: [1: 100, 2: 500], at: start)
        #expect(first == nil)
        // Process 2 was replaced by another one with the same number, and 3 is new.
        let second = counters.rates(of: [1: 400, 2: 20, 3: 900], at: start + .seconds(3))
        let rates = try #require(second)
        #expect(rates.map(\.pid) == [1])
        #expect(rates.map(\.value) == [100])
    }

    @Test(arguments: [ProcessMetric.cpu, .memory]) func readsThisMac(metric: ProcessMetric) throws {
        var sampler = ProcessSampler(metric)
        let sample = sampler.sample()
        let list = try #require(sample)
        #expect(list.count == 5)
        #expect(list.allSatisfy { !$0.name.isEmpty && !$0.value.isEmpty })
    }
}
