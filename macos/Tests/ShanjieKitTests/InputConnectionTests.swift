import XCTest
@testable import ShanjieKit

final class InputConnectionTests: XCTestCase {
    func testOnlyOneAttemptPerSwitch() {
        var state = InputConnection(selected: false)
        XCTAssertTrue(state.changed(selected: true, eligible: true))
        XCTAssertFalse(state.changed(selected: true, eligible: true))
        XCTAssertTrue(state.consume())
        XCTAssertFalse(state.consume())
    }

    func testActivationBeforeOrAfterNotificationPreventsIntervention() {
        var state = InputConnection(selected: false)
        state.connected(self)
        XCTAssertTrue(state.changed(selected: true, eligible: true))
        XCTAssertFalse(state.consume())
        XCTAssertFalse(state.changed(selected: false, eligible: false))
        XCTAssertTrue(state.changed(selected: true, eligible: true))
        state.connected(self)
        XCTAssertFalse(state.consume())
    }

    func testStartupDisabledAndSwitchAway() {
        var state = InputConnection(selected: true)
        XCTAssertFalse(state.changed(selected: true, eligible: true))
        _ = state.changed(selected: false, eligible: false)
        XCTAssertFalse(state.changed(selected: true, eligible: false))
        XCTAssertFalse(state.consume())
        _ = state.changed(selected: false, eligible: false)
        XCTAssertTrue(state.changed(selected: true, eligible: true))
        _ = state.changed(selected: false, eligible: false)
        XCTAssertFalse(state.consume())
    }

    func testActivationImmediatelyLostBeforeSelectionNotice() {
        var state = InputConnection(selected: false)
        state.connected(self)
        state.disconnected(self)
        XCTAssertTrue(state.changed(selected: true, eligible: true))
        XCTAssertTrue(state.consume())
    }

    func testDisconnectDuringSelectionWindow() {
        var state = InputConnection(selected: false)
        XCTAssertTrue(state.changed(selected: true, eligible: true))
        state.connected(self)
        state.disconnected(self)
        XCTAssertTrue(state.consume())
        XCTAssertFalse(state.consume())
    }

    func testReplacementConnectionEndsTheGap() {
        var state = InputConnection(selected: false)
        _ = state.changed(selected: true, eligible: true)
        state.connected(self)
        state.disconnected(self)
        state.connected(self)
        XCTAssertFalse(state.consume())
    }

    func testEarlyDisconnectAfterNoticeWithActivationFirst() {
        var state = InputConnection(selected: false)
        state.connected(self)
        XCTAssertTrue(state.changed(selected: true, eligible: true))
        state.disconnected(self, transient: true)
        XCTAssertTrue(state.consume())
    }

    func testKeyOrOrdinaryBlurPreventsIntervention() {
        for received in [true, false] {
            var state = InputConnection(selected: false)
            _ = state.changed(selected: true, eligible: true)
            state.connected(self, keyReceived: received)
            state.disconnected(self, transient: received)
            XCTAssertFalse(state.consume())
        }
    }

    func testStaleABCReadingBeforeResampleDoesNotLoseEarlyController() {
        for detached in [true, false] {
            var state = InputConnection(selected: false)
            state.connected(self)
            XCTAssertFalse(state.changed(selected: false, eligible: false))
            XCTAssertTrue(state.current === self)
            if detached { state.disconnected(self) }
            XCTAssertTrue(state.changed(selected: true, eligible: true))
            XCTAssertEqual(state.consume(), detached)
            XCTAssertFalse(state.consume())
        }
    }

    func testOldControllerCannotDisconnectReplacementAndRealSwitchClearsIt() {
        var state = InputConnection(selected: false)
        let old = NSObject()
        state.connected(old)
        _ = state.changed(selected: true, eligible: true)
        state.connected(self)
        state.disconnected(old)
        XCTAssertTrue(state.current === self)
        XCTAssertFalse(state.consume())
        _ = state.changed(selected: false, eligible: false)
        XCTAssertNil(state.current)
        XCTAssertTrue(state.changed(selected: true, eligible: true))
        XCTAssertTrue(state.consume())
    }

    func testControllerReleasedWithoutDeactivationDoesNotLeaveStaleAttachment() {
        for delivered in [false, true] {
            var state = InputConnection(selected: false)
            XCTAssertTrue(state.changed(selected: true, eligible: true))
            var controller: NSObject? = NSObject()
            state.connected(controller!, keyReceived: delivered)
            controller = nil
            XCTAssertNil(state.current)
            XCTAssertEqual(state.consume(), !delivered)
        }
    }

    func testUnseenRapidReselectionReplaysObservedSequenceOnce() {
        let start = ContinuousClock.now
        var state = InputConnection(selected: false)
        XCTAssertTrue(state.changed(selected: true, eligible: true, pid: 42, now: start))
        state.connected(self)
        state.disconnected(self)
        state.connected(self)
        XCTAssertFalse(state.consume(), "A live controller and silence alone cannot trigger a focus change")
        _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .milliseconds(1360))
        state.connected(self)
        XCTAssertTrue(state.changed(selected: true, eligible: true, pid: 42, now: start + .milliseconds(2756)))
        XCTAssertTrue(state.consume())
        XCTAssertFalse(state.consume())
    }

    func testReselectionDoesNotInterruptNormalTypingOrOtherApps() {
        for reason in ["firstKey", "secondKey", "earlyKey", "expired", "otherApp", "blur", "ineligible", "frontChanged"] {
            var state = InputConnection(selected: false)
            let start = ContinuousClock.now
            _ = state.changed(selected: true, eligible: true, pid: 42, now: start)
            state.connected(self)
            XCTAssertFalse(state.consume())
            if reason == "firstKey" { state.connected(self, keyReceived: true) }
            _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(1))
            if reason == "frontChanged" { state.cancelRetry() }
            state.connected(self, keyReceived: reason == "earlyKey")
            _ = state.changed(selected: true, eligible: reason != "ineligible",
                              pid: reason == "otherApp" ? 99 : 42,
                              now: start + .seconds(reason == "expired" ? 6 : 2))
            if reason == "secondKey" { state.connected(self, keyReceived: true) }
            if reason == "blur" { state.disconnected(self, transient: false) }
            XCTAssertFalse(state.consume(), reason)
        }
    }

    func testColdStartWhileSelectedNeverMovesFocusUntilRapidReselection() {
        let start = ContinuousClock.now
        for delivered in [true, false] {
            var state = InputConnection(selected: true, startupPID: 42, now: start)
            XCTAssertFalse(state.changed(selected: true, eligible: true, pid: 42, now: start))
            XCTAssertFalse(state.consume())
            if delivered { state.connected(self, keyReceived: true) }
            _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(1))
            _ = state.changed(selected: true, eligible: true, pid: 42, now: start + .seconds(2))
            state.connected(self)
            XCTAssertEqual(state.consume(), !delivered)
        }
    }

    func testDelayedCheckAfterLostABCNotificationOnlyCorrectsADetachedSession() {
        var state = InputConnection(selected: true)
        state.connected(self)
        XCTAssertFalse(state.correctMissedExit(stillSelected: false, eligible: true, pid: 42))
        XCTAssertTrue(state.current === self)
        state.disconnected(self, transient: false)
        XCTAssertFalse(state.correctMissedExit(stillSelected: true, eligible: true, pid: 42))
        XCTAssertTrue(state.correctMissedExit(stillSelected: false, eligible: true, pid: 42))
        XCTAssertFalse(state.consume())
        XCTAssertFalse(state.correctMissedExit(stillSelected: false, eligible: true, pid: 42))
        state.connected(self)
        XCTAssertTrue(state.changed(selected: true, eligible: true, pid: 42))
        XCTAssertFalse(state.consume())
    }
}

final class InputConnectionTestsForOffer: XCTestCase {
    func testIdleAndActivityBeforeSelectionNeverOffer() {
        var sample = DeliverySample()
        for elapsed in [0.1, 1, 5, 15] {
            XCTAssertFalse(sample.shouldOffer(elapsed: elapsed, lastDownAge: elapsed + 0.01))
        }
    }

    func testAllowTimeForDeliveryAndStopAfterOneOffer() {
        var sample = DeliverySample()
        XCTAssertFalse(sample.shouldOffer(elapsed: 0.5, lastDownAge: 0.1))
        XCTAssertFalse(sample.shouldOffer(elapsed: 0.7, lastDownAge: 0.3))
        XCTAssertTrue(sample.shouldOffer(elapsed: 1, lastDownAge: 0.6))
        XCTAssertFalse(sample.shouldOffer(elapsed: 2, lastDownAge: 0.1))
    }

    func testNewActivityRestartsGraceAndExpiredWindowStaysSilent() {
        var sample = DeliverySample()
        XCTAssertFalse(sample.shouldOffer(elapsed: 1, lastDownAge: 0.1))
        XCTAssertFalse(sample.shouldOffer(elapsed: 1.5, lastDownAge: 0.05))
        XCTAssertFalse(sample.shouldOffer(elapsed: DeliverySample.window + 1, lastDownAge: 1))
    }

    func testTypingLongAfterActivationStillOffers() {
        var sample = DeliverySample()
        XCTAssertFalse(sample.shouldOffer(elapsed: 70, lastDownAge: 71))
        XCTAssertTrue(sample.shouldOffer(elapsed: 72, lastDownAge: 0.5))
    }

    func testFirstKeyAfterCapsLockSwitchStillOffersWhenBothCountersMoveTogether() {
        var sample = DeliverySample()
        XCTAssertTrue(sample.shouldOffer(elapsed: 3, lastDownAge: 0.62, lastModifierAge: 0.615))
    }

    func testShortcutNeverOffersButTheNextPlainKeyDoes() {
        var sample = DeliverySample()
        XCTAssertFalse(sample.shouldOffer(elapsed: 5, lastDownAge: 0.5, lastModifierAge: 0.6, modifierHeld: true))
        XCTAssertFalse(sample.shouldOffer(elapsed: 5.2, lastDownAge: 0.7, lastModifierAge: 0.1))
        XCTAssertTrue(sample.shouldOffer(elapsed: 8, lastDownAge: 0.5, lastModifierAge: 2.9))
    }
}

extension InputConnectionTestsForOffer {
    /// The offer was shown, then the user switched to ABC and back: the keyboard way to accept it.
    func testReselectionAfterAnOfferReconnectsOnce() {
        let start = ContinuousClock.now
        var state = InputConnection(selected: true)
        state.connected(self)
        state.offered(pid: 42, now: start)
        XCTAssertFalse(state.consume(), "Showing the offer alone must not move focus")
        state.disconnected(self, transient: false)
        _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(11))
        XCTAssertFalse(state.consume())
        XCTAssertTrue(state.changed(selected: true, eligible: true, pid: 42, now: start + .seconds(12)))
        state.connected(self)
        XCTAssertTrue(state.acceptedOffer)
        XCTAssertTrue(state.consume())
        XCTAssertFalse(state.consume())
        state.disconnected(self, transient: false)
        _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(22))
        _ = state.changed(selected: true, eligible: true, pid: 42, now: start + .seconds(28))
        state.connected(self)
        XCTAssertFalse(state.consume(), "One offer, one reconnect")
    }

    /// IMK can activate, and even lead to an offer, before the notice of that same selection arrives.
    func testLateNoticeOfTheSameSelectionIsNotAnAnswerToTheOffer() {
        let start = ContinuousClock.now
        for staleReading in [false, true] {
            var state = InputConnection(selected: false)
            state.connected(self)
            state.offered(pid: 42, now: start)
            if staleReading { _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(1)) }
            _ = state.changed(selected: true, eligible: true, pid: 42, now: start + .seconds(2))
            XCTAssertFalse(state.acceptedOffer)
            XCTAssertFalse(state.consume(), "The user did nothing")
        }
    }

    /// The same, but the notice of entering was lost: leaving and coming back is still an answer.
    func testLeavingAndReturningAnswersTheOfferEvenIfTheEntryNoticeWasLost() {
        let start = ContinuousClock.now
        var state = InputConnection(selected: false)
        state.connected(self)
        state.offered(pid: 42, now: start)
        state.disconnected(self, transient: false)
        _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(2))
        _ = state.changed(selected: true, eligible: true, pid: 42, now: start + .seconds(3))
        state.connected(self)
        XCTAssertTrue(state.consume())
    }

    /// A field blur can clear the controller before that late notice. It still is not a user action.
    func testLateNoticeAfterABlurNeverMovesFocus() {
        let start = ContinuousClock.now
        for delivered in [false, true] {
            var state = InputConnection(selected: false)
            state.connected(self)
            _ = state.changed(selected: true, eligible: true, pid: 42, settled: true, now: start)
            XCTAssertFalse(state.consume())
            state.offered(pid: 42, now: start + .seconds(5))
            if delivered { state.connected(self, keyReceived: true) }
            state.disconnected(self, transient: false)
            XCTAssertFalse(state.changed(selected: true, eligible: true, pid: 42, now: start + .seconds(6)))
            XCTAssertFalse(state.consume())
        }
        // A key alone proves the selection, even before anything has confirmed it.
        var state = InputConnection(selected: false)
        state.connected(self, keyReceived: true)
        state.disconnected(self, transient: false)
        XCTAssertFalse(state.changed(selected: true, eligible: true, pid: 42, now: start))
        XCTAssertFalse(state.consume())
    }

    /// Leaving after the entry notice was lost, with each order of notice, resample and deactivation.
    func testLeavingIsSeenInEveryOrder() {
        let start = ContinuousClock.now
        for order in ["deactivateFirst", "noticeFirst", "staleThenSettled", "deactivateLast"] {
            var state = InputConnection(selected: false)
            state.connected(self)
            _ = state.changed(selected: true, eligible: true, pid: 42, settled: true, now: start)
            XCTAssertFalse(state.consume())
            state.offered(pid: 42, now: start + .seconds(5))
            if order == "deactivateFirst" { state.disconnected(self, transient: false) }
            _ = state.changed(selected: order == "staleThenSettled", eligible: true, pid: 42, now: start + .seconds(6))
            if order == "noticeFirst" { state.disconnected(self, transient: false) }
            _ = state.changed(selected: false, eligible: true, pid: 42, settled: true, now: start + .milliseconds(6080))
            state.disconnected(self, transient: false)
            XCTAssertFalse(state.consume(), order)
            XCTAssertTrue(state.changed(selected: true, eligible: true, pid: 42, now: start + .seconds(8)), order)
            state.connected(self)
            XCTAssertTrue(state.acceptedOffer, order)
            XCTAssertTrue(state.consume(), order)
        }
    }

    /// A stale reading of ABC that is corrected by the next one is not leaving.
    func testStaleABCReadingWithALiveControllerDoesNotAnswerTheOffer() {
        let start = ContinuousClock.now
        var state = InputConnection(selected: true)
        state.connected(self)
        state.offered(pid: 42, now: start)
        _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(5))
        _ = state.changed(selected: true, eligible: true, pid: 42, settled: true, now: start + .milliseconds(5080))
        XCTAssertFalse(state.acceptedOffer)
    }

    /// Found by the check after activation, then the field changes and its controller comes and goes at once.
    func testTransientFieldAfterTheCheckNeverMovesFocus() {
        var state = InputConnection(selected: false)
        state.connected(self)
        XCTAssertTrue(state.changed(selected: true, eligible: true, pid: 42, settled: true))
        state.connectionConfirmed()
        let next = NSObject()
        state.connected(next)
        state.disconnected(self)
        state.disconnected(next, transient: true)
        XCTAssertFalse(state.consume())
    }

    /// The check after activation can see the second selection before its notice does.
    func testCheckBeforeTheNoticeKeepsTheRapidRetryAndTheAnswer() {
        let start = ContinuousClock.now
        for offered in [false, true] {
            var state = InputConnection(selected: false)
            state.connected(self)
            _ = state.changed(selected: true, eligible: true, pid: 42, now: start)
            XCTAssertFalse(state.consume())
            if offered { state.offered(pid: 42, now: start + .seconds(1)) }
            state.disconnected(self, transient: false)
            _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(2))
            state.connected(self)
            XCTAssertTrue(state.changed(selected: true, eligible: true, pid: 42, settled: true, now: start + .seconds(3)))
            state.connectionConfirmed()
            XCTAssertFalse(state.changed(selected: true, eligible: true, pid: 42, now: start + .milliseconds(3010)))
            XCTAssertEqual(state.acceptedOffer, offered)
            XCTAssertTrue(state.consume())
            XCTAssertFalse(state.consume())
        }
    }

    func testNoticeAfterTheFirstKeyStartsNothing() {
        let start = ContinuousClock.now
        var state = InputConnection(selected: false)
        state.connected(self)
        state.connected(self, keyReceived: true)
        XCTAssertFalse(state.changed(selected: true, eligible: true, pid: 42, now: start))
        XCTAssertFalse(state.consume())
        state.disconnected(self, transient: false)
        _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(1))
        _ = state.changed(selected: true, eligible: true, pid: 42, now: start + .seconds(2))
        state.connected(self)
        XCTAssertFalse(state.consume(), "The first selection did receive a key")
    }

    func testRapidReselectionWithoutTypingNeverMovesFocus() {
        let start = ContinuousClock.now
        for (lastKeyAge, retries) in [(60.0, false), (2.5, false), (1.0, true)] {
            var state = InputConnection(selected: false)
            _ = state.changed(selected: true, eligible: true, pid: 42, lastKeyAge: 60, now: start)
            state.connected(self)
            XCTAssertFalse(state.consume())
            _ = state.changed(selected: false, eligible: true, pid: 42, lastKeyAge: lastKeyAge, now: start + .seconds(2))
            // Typed in ABC just before coming back: not a key this input method missed.
            _ = state.changed(selected: true, eligible: true, pid: 42, lastKeyAge: 0.1, now: start + .seconds(3))
            state.connected(self)
            XCTAssertEqual(state.consume(), retries)
        }
    }

    func testReselectionAfterAnOfferLeavesOtherCasesAlone() {
        for reason in ["key", "lateKey", "expired", "otherApp", "frontChanged", "ineligible"] {
            let start = ContinuousClock.now
            var state = InputConnection(selected: true)
            state.connected(self)
            state.offered(pid: 42, now: start)
            if reason == "key" { state.connected(self, keyReceived: true) }
            if reason == "frontChanged" { state.cancelRetry() }
            state.disconnected(self, transient: false)
            _ = state.changed(selected: false, eligible: true, pid: 42, now: start + .seconds(1))
            _ = state.changed(selected: true, eligible: reason != "ineligible", pid: reason == "otherApp" ? 99 : 42,
                              now: start + .seconds(reason == "expired" ? 16 : 2))
            state.connected(self, keyReceived: reason == "lateKey")
            XCTAssertFalse(state.consume(), reason)
        }
    }

    func testReactivationWithoutAnotherSourceNoticeCanOfferButNeverReconnect() {
        var state = InputConnection(selected: false)
        state.connected(self)
        XCTAssertTrue(state.changed(selected: true, eligible: true, pid: 42))
        state.disconnected(self, transient: false)
        _ = state.changed(selected: false, eligible: true, pid: 42)
        XCTAssertFalse(state.awaitingFirstKey)
        state.connected(self)
        XCTAssertTrue(state.awaitingFirstKey)
        XCTAssertFalse(state.consume())
        state.connected(self, keyReceived: true)
        XCTAssertFalse(state.awaitingFirstKey)
    }

    func testNewActivationTracksOnlyItsOwnController() {
        var state = InputConnection(selected: true)
        state.connected(self)
        state.connected(self, keyReceived: true)
        let next = NSObject()
        state.connected(next)
        state.disconnected(self)
        XCTAssertTrue(state.awaitingFirstKey)
        state.disconnected(next)
        XCTAssertFalse(state.awaitingFirstKey)
        XCTAssertFalse(state.consume())
    }
}
