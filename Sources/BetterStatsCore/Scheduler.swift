import Dispatch

/// Runs all samplers from a single timer, off the main thread.
///
/// Results of one tick reach the main actor together, in one hop. The public methods can be called from any thread
/// and take effect in the order they were called.
public actor Scheduler {
    public enum PauseReason: Hashable, Sendable {
        case systemSleep, displaySleep
    }

    private struct Job {
        let interval: Duration
        /// Returns the update to run on the main actor. While priming, a missing reading gives nil instead of an
        /// update, so the last known value stays on screen.
        let sample: (_ priming: Bool) -> (@MainActor @Sendable () -> Void)?
        let reset: () -> Void
    }

    private let queue = DispatchSerialQueue(label: "dev.whxx.betterstats.sampling", qos: .utility)
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var schedule: TickSchedule
    private let usesTimer: Bool
    private var jobs: [String: Job] = [:]
    private var pauseReasons: Set<PauseReason> = []
    private var timer: (any DispatchSourceTimer)?
    private var tick = 0

    public init(tick: Duration = .seconds(3)) {
        self.init(tick: tick, usesTimer: true)
    }

    /// Without a timer, tests drive the scheduler by calling `fire()`.
    init(tick: Duration, usesTimer: Bool) {
        schedule = TickSchedule(base: tick)
        self.usesTimer = usesTimer
    }

    // MARK: - Public interface

    /// The interval of modules that are sampled as often as the user chose.
    public static let everyTick = Duration.zero

    /// Starts sampling a module, replacing any earlier one with the same id.
    /// - Parameter makeSampler: runs on the sampling queue, where the sampler then stays.
    public nonisolated func add<S: Sampler>(
        _ id: String,
        every interval: Duration,
        makeSampler: @escaping @Sendable () -> S,
        update: @escaping @MainActor @Sendable (S.Reading?) -> Void
    ) {
        enqueue { $0.addJob(id, every: interval, sampler: makeSampler(), update: update) }
    }

    public nonisolated func remove(_ id: String) {
        enqueue { $0.removeJob(id) }
    }

    /// Changes how often the app wakes up. Other intervals are rounded to multiples of this one.
    public nonisolated func setTick(_ tick: Duration) {
        enqueue { $0.changeTick(tick) }
    }

    /// Sampling runs only while there is no reason to pause.
    public nonisolated func setPaused(_ paused: Bool, for reason: PauseReason) {
        enqueue { $0.updatePause(paused, reason) }
    }

    private nonisolated func enqueue(_ work: @escaping @Sendable (isolated Scheduler) -> Void) {
        queue.async { self.assumeIsolated(work) }
    }

    // MARK: - On the sampling queue

    private func addJob<S: Sampler>(
        _ id: String,
        every interval: Duration,
        sampler: S,
        update: @escaping @MainActor @Sendable (S.Reading?) -> Void
    ) {
        var sampler = sampler
        let job = Job(
            interval: interval,
            sample: { priming in
                let reading = sampler.sample()
                if priming && reading == nil { return nil }
                return { update(reading) }
            },
            reset: { sampler.reset() }
        )
        jobs[id] = job
        guard pauseReasons.isEmpty else { return }
        deliver([job.sample(true)])
        startTimer()
    }

    private func removeJob(_ id: String) {
        jobs[id] = nil
        if jobs.isEmpty { stopTimer() }
    }

    private func changeTick(_ tick: Duration) {
        guard schedule.base != tick else { return }
        schedule = TickSchedule(base: tick)
        if timer != nil { startTimer() }
    }

    private func updatePause(_ paused: Bool, _ reason: PauseReason) {
        let wasPaused = !pauseReasons.isEmpty
        if paused { pauseReasons.insert(reason) } else { pauseReasons.remove(reason) }
        let isPaused = !pauseReasons.isEmpty
        guard isPaused != wasPaused else { return }

        if isPaused {
            stopTimer()
        } else if !jobs.isEmpty {
            for job in jobs.values { job.reset() }
            deliver(jobs.values.map { $0.sample(true) })
            startTimer()
        }
    }

    /// Starts from the first tick, which comes after one second. That way rates appear quickly at launch, after waking
    /// and when a panel opens.
    private func startTimer() {
        stopTimer()
        tick = 0
        guard usesTimer else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let interval = schedule.base / .seconds(1)
        timer.schedule(deadline: .now() + min(1, interval), repeating: interval, leeway: .milliseconds(Int(interval * 200)))
        timer.setEventHandler { [weak self] in self?.assumeIsolated { $0.fire() } }
        timer.activate()
        self.timer = timer
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    func fire() {
        guard pauseReasons.isEmpty else { return }
        let due = jobs.values.filter { schedule.isDue($0.interval, atTick: tick) }
        tick += 1
        deliver(due.map { $0.sample(false) })
    }

    private func deliver(_ updates: [(@MainActor @Sendable () -> Void)?]) {
        let updates = updates.compactMap(\.self)
        guard !updates.isEmpty else { return }
        DispatchQueue.main.async {
            for update in updates { update() }
        }
    }
}
