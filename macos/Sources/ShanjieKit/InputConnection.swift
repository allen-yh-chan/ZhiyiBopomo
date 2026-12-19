import Foundation

/// A source change and an IMK activation can arrive in either order.
/// Never infer a missing connection from elapsed time without typing.
package struct InputConnection {
    private var selected: Bool
    // A stale ABC sample can arrive between IMK activation and deactivation.
    // Keep identity and attachment as one fact until an actual switch away.
    package private(set) weak var current: AnyObject?
    private var delivered = false
    // A controller may activate without a corresponding source-change notification.
    // This permits a passive offer only. It never sets pending or retry.
    package var awaitingFirstKey: Bool { current != nil && !delivered }
    private var pending = false
    private var firstSelection: (pid: Int32, time: ContinuousClock.Instant)?
    private var retry = false
    /// `left` becomes true only once the user has really switched away. A late notice for the selection that
    /// led to the offer also looks like a switch to this mode, and must not be taken as an answer.
    private var offer: (pid: Int32, time: ContinuousClock.Instant, left: Bool)?
    /// The check scheduled last came from an accepted offer, not from a quick reselection.
    package private(set) var acceptedOffer = false
    /// Little longer than the offer stays on screen, so an ignored offer does not affect a later switch.
    package static let offerLifetime: Duration = .seconds(15)

    package mutating func cancelRetry() {
        firstSelection = nil
        offer = nil
        retry = false
    }

    /// The reconnect offer is on screen. Switching away and back to this mode in the same app then
    /// counts as accepting it once. Showing the offer by itself never schedules anything.
    package mutating func offered(pid: Int32, now: ContinuousClock.Instant = .now) {
        offer = (pid, now, false)
    }

    /// The system says this mode is selected while a controller is live, but the notice has not arrived.
    /// Adopt the fact, so that a late notice of the same selection changes nothing. Schedules nothing.
    package mutating func confirmSelected(pid: Int32, now: ContinuousClock.Instant = .now) {
        guard !selected, current != nil else { return }
        selected = true
        firstSelection = (pid, now)
    }

    package init(selected: Bool, startupPID: Int32? = nil, now: ContinuousClock.Instant = .now) {
        self.selected = selected
        // The selection may have launched this process before observers existed.
        // Seed the retry window only. Startup itself never schedules a check.
        if selected, let startupPID { firstSelection = (startupPID, now) }
    }

    /// True schedules a check, not an immediate focus change. Activation can be transient.
    /// `lastKeyAge` is how long ago any key went down. It matters when leaving: without typing in between,
    /// a quick reselection is not a retry, and keys typed in the other source do not count.
    /// `settled` is a reading taken after the notice; the one taken with it can still be the previous source.
    package mutating func changed(selected: Bool, eligible: Bool, pid: Int32? = nil, lastKeyAge: TimeInterval = 0,
                                  settled: Bool = false, now: ContinuousClock.Instant = .now) -> Bool {
        // With the controller gone or the reading settled, this is the switch itself and not a stale sample.
        if !selected, settled || current == nil { offer?.left = true }
        guard selected != self.selected else { return false }
        self.selected = selected
        acceptedOffer = false
        // Only a second, explicit selection can retry a live but silent controller.
        // A normal selection followed by idle time never moves focus.
        if !eligible || pid != firstSelection?.pid { firstSelection = nil }
        pending = selected && eligible
        retry = false
        if !selected {
            current = nil
            if let firstSelection, .seconds(lastKeyAge) >= now - firstSelection.time { self.firstSelection = nil }
        } else {
            let accepted = eligible && offer.map {
                $0.left && $0.pid == pid && now - $0.time <= Self.offerLifetime
            } == true
            offer = nil
            guard eligible, let pid else { return pending }
            if accepted {
                retry = true
                acceptedOffer = true
                firstSelection = nil
            } else if let firstSelection, now - firstSelection.time <= .seconds(4) {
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
    package mutating func correctMissedExit(stillSelected: Bool, eligible: Bool, pid: Int32?,
                                            lastKeyAge: TimeInterval = 0) -> Bool {
        guard selected, current == nil, !stillSelected else { return false }
        _ = changed(selected: false, eligible: eligible, pid: pid, lastKeyAge: lastKeyAge)
        return true
    }

    package mutating func connected(_ controller: AnyObject, keyReceived: Bool = false) {
        current = controller
        delivered = keyReceived
        if keyReceived {
            // A key can only arrive while this mode is selected, whether or not the notice has come.
            selected = true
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
    /// Long enough to read a conversation before replying.
    package static let window: TimeInterval = 600
    /// Poll quickly at first, then at half the rate.
    package static func interval(elapsed: TimeInterval) -> Duration { .milliseconds(elapsed < 15 ? 250 : 500) }
    private var offered = false

    package init() {}

    /// A modifier held now, or released clearly after the last key, means that key was probably a shortcut the app
    /// handled itself. The first key after a Caps Lock switch can move both counters at the same moment, so a tie
    /// must still offer: a needless offer costs less than a missing one.
    package mutating func shouldOffer(elapsed: TimeInterval, lastDownAge: TimeInterval,
                                      lastModifierAge: TimeInterval = .infinity, modifierHeld: Bool = false) -> Bool {
        guard !modifierHeld, lastModifierAge >= lastDownAge - 0.04 else { return false }
        guard !offered, elapsed <= Self.window, lastDownAge >= 0.35, lastDownAge < elapsed else { return false }
        offered = true
        return true
    }
}
