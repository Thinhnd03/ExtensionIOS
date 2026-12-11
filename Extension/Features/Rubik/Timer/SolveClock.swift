import Foundation

/// The solve timer's clock, one control for every way in (a finger on the timer area, Space on a keyboard):
/// - stopped: press and hold → the clock shows 0 and stands still; after `holdTime` it is armed; let go then → a new
///   solve starts from 0 (let go sooner → nothing starts: a slip never starts a solve);
/// - running: press → it stops at once and the time is kept (once); letting go after that changes nothing.
/// The solves stay until `reset()` (only while the screen is open); each can be deleted (a solve timed by mistake);
/// holding for a new solve never clears them.
@Observable
final class SolveClock {
    enum State { case stopped, holding, armed, running }

    /// How long the press must be held before letting go starts a solve.
    static let holdTime: Duration = .milliseconds(500)

    private(set) var state = State.stopped
    /// The time shown while not running (the last solve, or 0).
    private(set) var elapsed: TimeInterval = 0
    private(set) var solves: [TimeInterval] = []
    private var startedAt = Date()
    /// The press that stopped a solve: its release must not start a new one.
    private var stopPress = false
    /// Arms the clock once the press has been held for `holdTime`.
    private var holdTask: Task<Void, Never>?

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
            holdTask = Task { [weak self] in
                try? await Task.sleep(for: Self.holdTime)
                guard !Task.isCancelled, let self, self.state == .holding else { return }
                self.state = .armed
            }
        case .holding, .armed:
            break
        }
    }

    func release() {
        if stopPress {
            stopPress = false
            return
        }
        holdTask?.cancel()
        switch state {
        case .holding:
            state = .stopped
        case .armed:
            startedAt = Date()
            state = .running
        case .stopped, .running:
            break
        }
    }

    /// The hold was lost (the gesture taken by the system): no solve starts.
    func cancel() {
        stopPress = false
        holdTask?.cancel()
        if state == .holding || state == .armed { state = .stopped }
    }

    /// One solve gone (timed by mistake); the clock is left as it is.
    func remove(at index: Int) {
        guard solves.indices.contains(index) else { return }
        solves.remove(at: index)
    }

    /// Every solve and the average gone, the clock stopped at 0.
    func reset() {
        holdTask?.cancel()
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
