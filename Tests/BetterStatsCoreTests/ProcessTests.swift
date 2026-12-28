import Darwin
import Foundation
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
        let helper = ProcessUse(id: 1, path: "/Applications/A.app/Contents/Frameworks/A Helper.app/Contents/MacOS/A Helper", value: "", quittable: nil)
        #expect(helper.appPath == "/Applications/A.app")
        #expect(helper.name == "A Helper")
        #expect(ProcessUse(id: 1, path: "/usr/libexec/logd", value: "", quittable: nil).appPath == nil)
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

@Suite struct ProcessQuitterTests {
    private let identity = ProcessIdentity(pid: 500, userID: 501, startTime: 1000)

    @Test func onlyTheUsersOwnProcesses() {
        #expect(ProcessQuitter.allows(identity, user: 501, ownPID: 42))
        #expect(!ProcessQuitter.allows(identity, user: 502, ownPID: 42))
        #expect(!ProcessQuitter.allows(identity, user: 501, ownPID: 500))
        #expect(ProcessQuitter.identity(ofQuittable: 1, path: "/tmp/launchd") == nil)
        #expect(ProcessQuitter.identity(ofQuittable: getpid(), path: "/tmp/tests") == nil)
    }

    @Test(arguments: [
        "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow",
        "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder",
        "/System/Volumes/Preboot/Cryptexes/OS/System/Library/Frameworks/WebKit.framework/WebContent",
        "/usr/libexec/trustd", "/usr/sbin/cfprefsd",
    ])
    func partsOfMacOS(path: String) {
        #expect(ProcessQuitter.isSystem(path))
    }

    @Test(arguments: ["/Applications/A.app/Contents/MacOS/A", "/System/Applications/Mail.app/Contents/MacOS/Mail", "/usr/bin/yes", "/opt/homebrew/bin/node"])
    func programsOfTheUser(path: String) {
        #expect(!ProcessQuitter.isSystem(path))
    }

    /// A new process with the same number started later.
    @Test(arguments: [ProcessQuitter.Method.quit, .forceQuit]) func neverQuitsAReusedProcessID(method: ProcessQuitter.Method) {
        for now in [ProcessIdentity(pid: 500, userID: 501, startTime: 2000), nil] {
            #expect(throws: ProcessQuitter.Failure.ended) {
                try ProcessQuitter.quit(identity, method, current: { _ in now }, quitApp: { _, _ in Issue.record("quit an app"); return true }) {
                    _, _ in Issue.record("sent a signal"); return true
                }
            }
        }
    }

    @Test func appsAreAskedInsteadOfSignalled() throws {
        try ProcessQuitter.quit(identity, .quit, current: { _ in identity }, quitApp: { pid, _ in pid == 500 }) {
            _, _ in Issue.record("sent a signal"); return true
        }
        #expect(throws: ProcessQuitter.Failure.refused) {
            try ProcessQuitter.quit(identity, .quit, current: { _ in identity }, quitApp: { _, _ in false }, signal: { _, _ in false })
        }
    }

    @Test(arguments: [(ProcessQuitter.Method.quit, SIGTERM), (.forceQuit, SIGKILL)])
    func quitsARealProcess(method: ProcessQuitter.Method, signal: Int32) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sleep")
        process.arguments = ["30"]
        try process.run()
        let identity = try #require(ProcessQuitter.identity(ofQuittable: process.processIdentifier, path: "/bin/sleep"))
        try ProcessQuitter.quit(identity, method) { _, _ in false }
        process.waitUntilExit()
        #expect(process.terminationReason == .uncaughtSignal)
        #expect(process.terminationStatus == signal)
        #expect(throws: ProcessQuitter.Failure.ended) { try ProcessQuitter.quit(identity, method) { _, _ in false } }
    }
}
