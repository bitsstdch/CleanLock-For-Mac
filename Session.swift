import Foundation

enum Scope: Equatable {
    case global, window
}

enum Finish: Equatable {
    case elapsed, escaped, interrupted
}

/// All state is local to one session. ContinuousClock also advances during sleep.
struct CleaningSession {
    static let choices = [15, 60, 120, 300]
    let scope: Scope
    let seconds: Int
    let deadline: ContinuousClock.Instant
    private var firstEscape: ContinuousClock.Instant?
    private(set) var presses = 0
    private(set) var result: Finish?

    init(scope: Scope, seconds: Int, now: ContinuousClock.Instant = .now) {
        precondition(Self.choices.contains(seconds))
        self.scope = scope
        self.seconds = seconds
        deadline = now.advanced(by: .seconds(seconds))
    }

    func remaining(at now: ContinuousClock.Instant = .now) -> TimeInterval {
        let d = now.duration(to: deadline).components
        let interval = Double(d.seconds) + Double(d.attoseconds) / 1e18
        return min(Double(seconds), max(0, interval))
    }

    mutating func check(at now: ContinuousClock.Instant = .now) {
        guard result == nil else { return }
        if now >= deadline { result = .elapsed }
        if let firstEscape, now - firstEscape > .seconds(2) { reset() }
    }

    // Count releases only. Holding a key down must not trigger the shortcut.
    mutating func keyReleased(isEscape: Bool, at now: ContinuousClock.Instant = .now) {
        check(at: now)
        guard result == nil else { return }
        guard isEscape else { reset(); return }
        if presses == 0 { firstEscape = now }
        presses += 1
        if presses == 3 { result = .escaped }
    }

    mutating func interrupt() {
        if result == nil { result = .interrupted }
    }

    private mutating func reset() {
        firstEscape = nil
        presses = 0
    }
}
