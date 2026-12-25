import Foundation
import Testing

/// What others read when someone in the Link group changes the timer ("Mira <action>").
struct LinkDescribeTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func idle(_ phase: Phase = .focus, mode: TimerMode = .pomodoro, min: Double = 25) -> SharedTimer {
        SharedTimer(phase: phase, mode: mode, state: .idle, total: min * 60)
    }
    func running(_ phase: Phase = .focus, mode: TimerMode = .pomodoro, min: Double = 25, started: Date? = nil) -> SharedTimer {
        let start = started ?? now
        return SharedTimer(phase: phase, mode: mode, state: .running, total: min * 60,
                           endsAt: start.addingTimeInterval(min * 60), startedAt: start)
    }
    func paused(_ phase: Phase = .focus, mode: TimerMode = .pomodoro, min: Double = 25, started: Date? = nil) -> SharedTimer {
        SharedTimer(phase: phase, mode: mode, state: .paused, total: min * 60,
                    pausedRemaining: 600, startedAt: started ?? now)
    }
    func finished(_ phase: Phase = .focus, min: Double = 25) -> SharedTimer {
        SharedTimer(phase: phase, mode: .pomodoro, state: .finished, total: min * 60, startedAt: now)
    }

    func say(_ old: SharedTimer, _ new: SharedTimer) -> String { SharedTimer.describe(from: old, to: new) }

    @Test func starts() {
        #expect(say(idle(), running()) == "started 25 min of focus")
        #expect(say(idle(.shortBreak, min: 5), running(.shortBreak, min: 5)) == "started a short break")
        #expect(say(idle(mode: .flowtime), running(mode: .flowtime)) == "started Flowtime")
    }

    @Test func pausesAndResumes() {
        #expect(say(running(), paused()) == "paused")
        #expect(say(paused(), running()) == "resumed")
    }

    @Test func resets() {
        #expect(say(running(), idle()) == "reset the timer")
        #expect(say(paused(), idle()) == "reset the timer")
    }

    @Test func changesTimeAndMode() {
        #expect(say(idle(), idle(min: 40)) == "set the timer to 40 min")
        #expect(say(idle(), idle(mode: .flowtime)) == "switched to Flowtime")
        #expect(say(idle(mode: .flowtime), idle()) == "switched to Pomodoro")
    }

    @Test func addsTime() {
        #expect(say(running(), running(min: 30)) == "added 5 min")
        // Reopened right at the end, and after 8 minutes of overtime: 5 minutes added either way.
        #expect(SharedTimer.describe(from: finished(), to: running(min: 30),
                                     now: now.addingTimeInterval(25 * 60)) == "added 5 min")
        #expect(SharedTimer.describe(from: finished(), to: running(min: 38),
                                     now: now.addingTimeInterval(33 * 60)) == "added 5 min")
    }

    @Test func removesTime() {
        #expect(say(running(), running(min: 20)) == "removed 5 min")
        #expect(say(paused(), paused(min: 24)) == "removed 1 min")
        #expect(say(paused(), running(min: 20)) == "resumed and removed 5 min")
    }

    @Test func movesOnAfterASession() {
        #expect(say(finished(), idle(.shortBreak, min: 5)) == "switched to a short break")
        #expect(say(finished(), running(.longBreak, min: 15, started: now.addingTimeInterval(60))) == "started a long break")
        #expect(say(finished(.shortBreak, min: 5), idle()) == "is ready for the next focus")
    }

    @Test func skips() {
        #expect(say(running(), idle(.shortBreak, min: 5)) == "skipped to a short break")
        #expect(say(running(), running(.shortBreak, min: 5)) == "skipped to a short break")
        #expect(say(running(.shortBreak, min: 5), idle()) == "skipped to the next focus")
        #expect(say(idle(), idle(.longBreak, min: 15)) == "skipped to a long break")
    }

    @Test func flowtimeStops() {
        let flowing = running(mode: .flowtime, min: 0)
        #expect(say(flowing, idle(.shortBreak, mode: .flowtime, min: 8)) == "stopped Flowtime")
        #expect(say(flowing, running(.shortBreak, mode: .flowtime, min: 8)) == "stopped Flowtime")
    }

    @Test func endsEarly() {
        #expect(say(running(), finished()) == "finished focus early")
        #expect(say(running(.shortBreak, min: 5), finished(.shortBreak, min: 5)) == "ended the break early")
    }
}

/// Timers from other devices (or an old save) can't carry values that would crash the app.
struct SharedTimerSanitizingTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func leavesRealTimersAlone() {
        let running = SharedTimer(phase: .focus, mode: .pomodoro, state: .running, total: 1500,
                                  endsAt: now.addingTimeInterval(1380.25), startedAt: now.addingTimeInterval(-119.75))
        #expect(running.sanitized(at: now) == running)
        let flowing = SharedTimer(phase: .focus, mode: .flowtime, state: .running, total: 12 * 3600,
                                  endsAt: now.addingTimeInterval(12 * 3600), startedAt: now)
        #expect(flowing.sanitized(at: now) == flowing)
        let paused = SharedTimer(phase: .focus, mode: .pomodoro, state: .paused, total: 1500,
                                 pausedRemaining: 600, startedAt: now.addingTimeInterval(-60 * 86400))
        #expect(paused.sanitized(at: now) == paused)
    }

    @Test(arguments: [1e300, -1e300, .infinity, -.infinity, .nan])
    func boundsAbsurdValues(value: Double) throws {
        let t = SharedTimer(phase: .focus, mode: .pomodoro, state: .running, total: value,
                            endsAt: Date(timeIntervalSince1970: value), pausedRemaining: value,
                            startedAt: Date(timeIntervalSince1970: value)).sanitized(at: now)
        let allowed = 0...SharedTimer.maxLength
        #expect(allowed.contains(t.total))
        #expect(allowed.contains(try #require(t.pausedRemaining)))
        #expect(try #require(t.endsAt).timeIntervalSince(now) <= SharedTimer.maxLength)
        #expect(try #require(t.startedAt).timeIntervalSince(now) <= 60)
        #expect(TimeFormat.clock(try #require(t.endsAt).timeIntervalSince(now)).isEmpty == false)
    }
}
