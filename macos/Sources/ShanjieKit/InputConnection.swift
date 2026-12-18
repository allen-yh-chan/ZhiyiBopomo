import Foundation

/// A source change and an IMK activation can arrive in either order.
/// Never infer a missing connection from elapsed time without typing.
package struct InputConnection {
    private var selected: Bool
    // A stale ABC sample can arrive between IMK activation and deactivation.
    // Keep identity and attachment as one fact until an actual switch away.
    package private(set) weak var current: AnyObject?
    private var pending = false
    private var firstSelection: (pid: Int32, time: ContinuousClock.Instant)?
    private var retry = false

    package mutating func cancelRetry() {
        firstSelection = nil
        retry = false
    }

    package init(selected: Bool, startupPID: Int32? = nil, now: ContinuousClock.Instant = .now) {
        self.selected = selected
        // The selection may have launched this process before observers existed.
        // Seed the retry window only. Startup itself never schedules a check.
        if selected, let startupPID { firstSelection = (startupPID, now) }
    }

    /// True schedules a check, not an immediate focus change. Activation can be transient.
    package mutating func changed(selected: Bool, eligible: Bool, pid: Int32? = nil,
                                  now: ContinuousClock.Instant = .now) -> Bool {
        guard selected != self.selected else { return false }
        self.selected = selected
        // Only a second, explicit selection can retry a live but silent controller.
        // A normal selection followed by idle time never moves focus.
        if !eligible || pid != firstSelection?.pid { firstSelection = nil }
        pending = selected && eligible
        retry = false
        if !selected {
            current = nil
        } else if eligible, let pid {
            if let firstSelection, now - firstSelection.time <= .seconds(4) {
                retry = true
                self.firstSelection = nil
            } else {
                firstSelection = (pid, now)
            }
        }
        return pending
    }

    // An IMK deactivation can be the only notification of a switch to ABC.
    // This check may clear a stale selection but must never start recovery.
    package mutating func correctMissedExit(stillSelected: Bool, eligible: Bool, pid: Int32?) -> Bool {
        guard selected, current == nil, !stillSelected else { return false }
        _ = changed(selected: false, eligible: eligible, pid: pid)
        return true
    }

    package mutating func connected(_ controller: AnyObject, keyReceived: Bool = false) {
        current = controller
        if keyReceived {
            pending = false
            cancelRetry()
        }
    }

    package mutating func disconnected(_ controller: AnyObject, transient: Bool = true) {
        guard current === controller else { return }
        current = nil
        if !transient { pending = false }
    }

    package mutating func consume() -> Bool {
        guard pending else { return false }
        pending = false
        guard current == nil || retry else { return false }
        cancelRetry()
        return true
    }
}

/// Activity is session-wide. It can justify offering help, never taking focus.
package struct DeliverySample {
    package static let window: TimeInterval = 15
    private var offered = false

    package init() {}

    package mutating func shouldOffer(elapsed: TimeInterval, lastDownAge: TimeInterval) -> Bool {
        guard !offered, elapsed <= Self.window, lastDownAge >= 0.35, lastDownAge < elapsed else { return false }
        offered = true
        return true
    }
}
