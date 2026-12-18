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
        XCTAssertFalse(sample.shouldOffer(elapsed: 16, lastDownAge: 1))
    }
}
