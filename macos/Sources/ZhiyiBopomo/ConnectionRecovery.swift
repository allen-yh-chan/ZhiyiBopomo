import AppKit
import Carbon
import ShanjieInstall
import ShanjieKit
import SwiftUI

/// Optional, one attempt per selection. No event taps, synthesized keys or input source changes.
@MainActor
final class ConnectionRecovery {
    static let preference = "recoverMissingInputConnection"
    static let shared = ConnectionRecovery()
    private var state = InputConnection(selected: false)
    private var activationTime: ContinuousClock.Instant?
    private var exitCheck: Task<Void, Never>?
    private var resample: Task<Void, Never>?
    private var attempt: Task<Void, Never>?

    private var observation: Task<Void, Never>?
    private var offer: NSPanel?
    private var offeredClient: NSRunningApplication?

    private var enabled: Bool { UserDefaults.standard.bool(forKey: Self.preference) }
    private var selected: Bool { Registration.isCurrentMode(bundleID: ZhiyiBopomo.bundleID) }

    private func trace(_ decision: DiagLog.Recovery) {
        guard enabled, !IsSecureEventInputEnabled() else { return }
        App.shell.diag.recordRecovery(decision)
    }

    func start() {
        guard ZhiyiBopomo.isInputMethod else { return }
        let startupPID = NSWorkspace.shared.frontmostApplication.flatMap {
            eligible($0) ? $0.processIdentifier : nil
        }
        state = InputConnection(selected: selected, startupPID: startupPID)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(sourceChanged),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil,
            // Once this process has been active (every reconnect does that), AppKit suspends ordinary
            // distributed notifications and source changes arrive late, stale or not at all.
            suspensionBehavior: .deliverImmediately)
    }

    // A missed switch away must not make the next selection look like a duplicate.
    // A change of front app alone must never initiate a recovery.
    @objc private func frontChanged(_ notification: Notification) {
        stopWatching()
        guard enabled else { return }
        state.cancelRetry()
        if !NSApp.isActive, let attempt {
            trace(.frontChanged)
            attempt.cancel()
            self.attempt = nil
        }
        guard !selected else { return }
        _ = state.changed(selected: false, eligible: false)
    }

    func connected(_ controller: ZhiyiBopomoInputController, keyReceived: Bool = false) {
        if keyReceived && observation != nil { stopWatching() }
        if keyReceived && state.current === controller && activationTime == nil && attempt == nil { return }
        exitCheck?.cancel()
        exitCheck = nil
        activationTime = keyReceived ? nil : .now
        state.connected(controller, keyReceived: keyReceived)
        if !keyReceived, enabled {
            // Do not query TIS or the front app synchronously in activateServer.
            // Let queued source and focus changes settle, then verify this activation.
            let start = ProcessInfo.processInfo.systemUptime
            Task { [weak self, weak controller] in
                var refusal = DiagLog.Recovery.ineligible
                // The source or front app can still be settling at the first look.
                for delay in [100, 200, 400, 800] {
                    try? await Task.sleep(for: .milliseconds(delay))
                    guard let self, let controller, self.enabled, self.state.current === controller,
                          self.state.awaitingFirstKey, self.observation == nil else { return }
                    guard self.selected else { refusal = .unselected; continue }
                    guard let client = NSWorkspace.shared.frontmostApplication,
                          self.eligible(client) else { refusal = .ineligible; continue }
                    // Stands in for a late or lost notice, which then changes nothing when it comes.
                    self.observeSelection()
                    self.state.connectionConfirmed()
                    self.watch(client, start: start)
                    self.trace(.watching)
                    return
                }
                self?.trace(refusal)
            }
        }
        if keyReceived, let attempt {
            trace(.delivered)
            attempt.cancel()
            self.attempt = nil
        }
    }

    func disconnected(_ controller: ZhiyiBopomoInputController) {
        guard state.current === controller else { return }
        // Keep the existing check only for a nearly immediate IMK teardown.
        // A normal blur or a previously delivered key should not take focus back.
        let transient = activationTime.map { $0.duration(to: .now) <= .milliseconds(20) } ?? false
        activationTime = nil
        if !transient { stopWatching() }
        if attempt != nil { trace(transient ? .transient : .detached) }
        state.disconnected(controller, transient: transient)
        guard enabled else { return }
        exitCheck = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            guard let self, self.enabled else { return }
            let app = NSWorkspace.shared.frontmostApplication
            if self.state.correctMissedExit(stillSelected: self.selected, eligible: app.map(self.eligible) == true,
                                            pid: app?.processIdentifier, lastKeyAge: Self.lastKeyAge) {
                self.attempt?.cancel()
                self.attempt = nil
            }
        }
    }

    private static var lastKeyAge: TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
    }

    private func eligible(_ app: NSRunningApplication) -> Bool {
        enabled &&
        !IsSecureEventInputEnabled() && app.isActive && !app.isTerminated &&
        app.activationPolicy == .regular && app.processIdentifier != getpid() &&
        !App.shell.composing && !NSApp.isActive
    }

    @objc private func sourceChanged(_ notification: Notification) {
        guard enabled else { return }
        observeSelection(notified: true)
        // A distributed notification can precede the local TIS cache refresh.
        resample?.cancel()
        resample = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
            self?.observeSelection()
        }
    }

    private func observeSelection(notified: Bool = false) {
        let on = selected
        if notified { trace(on ? .noticeOn : .noticeOff) }
        if !on {
            stopWatching()
            attempt?.cancel()
            attempt = nil
        }
        let client = NSWorkspace.shared.frontmostApplication
        guard state.changed(selected: on, eligible: client.map(eligible) == true, pid: client?.processIdentifier,
                            lastKeyAge: Self.lastKeyAge, settled: !notified),
              let client else { return }
        watch(client)
        trace(.scheduled)
        if state.acceptedOffer { trace(.accepted) }
        attempt = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            // Keep the panel cancellable and never clear a newer selection's task.
            defer { if !Task.isCancelled { self.attempt = nil } }
            guard self.state.consume() else { self.trace(.inactive); return }
            guard self.selected, self.eligible(client) else { self.trace(.skipped); return }
            self.stopWatching()
            self.trace(.attempted)
            await self.reconnect(client)
        }
    }

    private func reconnect(_ client: NSRunningApplication) async {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 168, height: 30),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "知意注音"
        let label = NSTextField(labelWithString: "正在重新連接輸入欄位…")
        label.frame.origin = NSPoint(x: 10, y: 8)
        panel.contentView?.addSubview(label)
        panel.center()
        defer { panel.orderOut(nil) }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // Source changes can cancel the original task while the panel is becoming
        // active. Returning focus must finish independently of that cancellation.
        await Task { @MainActor in
            let workspace = NSWorkspace.shared
            for _ in 0..<20 {
                if NSApp.isActive && workspace.frontmostApplication == .current { break }
                if let front = workspace.frontmostApplication, front != client && front != .current { return }
                try? await Task.sleep(for: .milliseconds(20))
            }
            guard NSApp.isActive, workspace.frontmostApplication == .current else { return }
            try? await Task.sleep(for: .milliseconds(150))
            for _ in 0..<2 {
                guard NSApp.isActive, workspace.frontmostApplication == .current,
                      !client.isTerminated, !IsSecureEventInputEnabled() else { return }
                NSApp.yieldActivation(to: client)
                client.activate(from: .current, options: [])
                for _ in 0..<10 {
                    try? await Task.sleep(for: .milliseconds(20))
                    if workspace.frontmostApplication == client {
                        self.trace(.returnConfirmed)
                        return
                    }
                    if let front = workspace.frontmostApplication, front != .current { return }
                }
            }
            self.trace(.returnFailed)
        }.value
    }
}

// No event tap. Sample only until the first delivered key or a short deadline.
// A shortcut handled by the host can produce the same signal as a lost key.
extension ConnectionRecovery {
    private func stopWatching() {
        observation?.cancel()
        observation = nil
        offer?.orderOut(nil)
        offer = nil
        offeredClient = nil
    }

    private func watch(_ app: NSRunningApplication, start: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        stopWatching()
        observation = Task { [weak self] in
            var sample = DeliverySample()
            var shownAt: TimeInterval?
            while !Task.isCancelled {
                let waited = ProcessInfo.processInfo.systemUptime - start
                do { try await Task.sleep(for: DeliverySample.interval(elapsed: waited)) } catch { return }
                guard let self, !Task.isCancelled else { return }
                let now = ProcessInfo.processInfo.systemUptime
                guard self.eligible(app), NSWorkspace.shared.frontmostApplication == app,
                      self.selected, self.state.awaitingFirstKey else { self.stopWatching(); return }
                if let shownAt {
                    if now - shownAt >= 12 { self.stopWatching(); return }
                    continue
                }
                guard now - start <= DeliverySample.window else { self.stopWatching(); return }
                let age = Self.lastKeyAge
                let modifierAge = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .flagsChanged)
                let held = !CGEventSource.flagsState(.combinedSessionState)
                    .isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate])
                if sample.shouldOffer(elapsed: now - start, lastDownAge: age,
                                      lastModifierAge: modifierAge, modifierHeld: held) {
                    self.showOffer(app)
                    shownAt = now
                }
            }
        }
    }

    private func showOffer(_ app: NSRunningApplication) {
        guard let frame = NSScreen.main?.visibleFrame else { return }
        let panel = PanelWindow(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                                backing: .buffered, defer: true)
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let host = NSHostingView(rootView: ReconnectButton { [weak self, weak panel] in
            guard let panel else { return }
            self?.acceptOffer(panel)
        })
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        panel.setFrameOrigin(NSPoint(x: frame.maxX - panel.frame.width - 18, y: frame.minY + 18))
        offer = panel
        offeredClient = app
        panel.orderFrontRegardless()
        state.offered(pid: app.processIdentifier)
        trace(.offered)
    }

    private func acceptOffer(_ panel: NSPanel) {
        guard offer === panel, let app = offeredClient else { return }
        stopWatching()
        state.cancelRetry()  // One offer, one reconnect: a later switch must not accept it again.
        Task { @MainActor in
            guard self.eligible(app), NSWorkspace.shared.frontmostApplication == app,
                  self.selected, self.state.current != nil else { return }
            self.trace(.accepted)
            await self.reconnect(app)
        }
    }
}

private struct ReconnectButton: View {
    let reconnect: () -> Void

    var body: some View {
        Button(action: reconnect) {
            HStack(spacing: 10) {
                Text("知")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Color(red: 0.16, green: 0.45, blue: 0.40).gradient,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("重連知意")
                        .font(.system(size: 15, weight: .semibold))
                    Text("點一下，或切到 ABC 再切回來")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.leading, 8)
            .padding(.trailing, 16)
            .frame(height: 46)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Capsule())
        .help("打不出注音時，短暫切換焦點再回到原 App，已輸入的英數會保留")
        .fixedSize()
    }
}
