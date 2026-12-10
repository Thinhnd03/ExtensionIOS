import Foundation

/// The solve timer's clock, one control for every way in (a finger on the timer area, Space on a keyboard):
/// - stopped: press and hold → the clock shows 0 and stands still; let go → a new solve starts from 0;
/// - running: press → it stops at once and the time is kept (once); letting go after that changes nothing.
/// The solves stay until `reset()` (only while the app is open); holding for a new solve never clears them.
@Observable
final class SolveClock {
    enum State { case stopped, holding, running }

    private(set) var state = State.stopped
    /// The time shown while not running (the last solve, or 0).
    private(set) var elapsed: TimeInterval = 0
    private(set) var solves: [TimeInterval] = []
    private var startedAt = Date()
    /// The press that stopped a solve: its release must not start a new one.
    private var stopPress = false

    /// The time to show at `date` (the clock runs between frames).
    func time(at date: Date) -> TimeInterval {
        state == .running ? max(0, date.timeIntervalSince(startedAt)) : elapsed
    }

    func press() {
        switch state {
        case .running:
            elapsed = Date().timeIntervalSince(startedAt)
            solves.append(elapsed)
            state = .stopped
            stopPress = true
        case .stopped:
            elapsed = 0
            state = .holding
        case .holding:
            break
        }
    }

    func release() {
        if stopPress {
            stopPress = false
            return
        }
        guard state == .holding else { return }
        startedAt = Date()
        state = .running
    }

    /// Every solve and the average gone, the clock stopped at 0.
    func reset() {
        solves = []
        elapsed = 0
        state = .stopped
        stopPress = false
    }

    /// The mean of the solves; with `trim`, exactly one fastest and one slowest left out (even when equal).
    /// nil: no solves, or fewer than 3 with `trim`.
    func average(trim: Bool) -> TimeInterval? {
        var times = solves
        if trim {
            guard times.count >= 3 else { return nil }
            times = Array(times.sorted().dropFirst().dropLast())
        }
        return times.isEmpty ? nil : times.reduce(0, +) / Double(times.count)
    }

    /// mm:ss.cc, the hundredths cut (not rounded), as cubing timers show them.
    nonisolated static func format(_ time: TimeInterval) -> String {
        let cs = Int((time * 100).rounded(.down))
        return String(format: "%02d:%02d.%02d", cs / 6000, cs / 100 % 60, cs % 100)
    }
}
