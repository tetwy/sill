import AppKit
import SillCore

/// Watches left clicks for two things: the red close button and Dock icons.
final class MouseWatcher {
    private let settings = Settings.shared
    private let restorer: WindowRestorer
    private var monitors: [Any] = []
    private var closePress: (pid: pid_t, window: AXUIElement, at: CGPoint)?
    private var dockPress: (app: NSRunningApplication, wasFront: Bool, at: CGPoint, time: TimeInterval)?
    private var lastActivation: TimeInterval = 0

    init(restorer: WindowRestorer) { self.restorer = restorer }

    func start() {
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] in self?.down($0) },
            NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] in self?.up($0) },
        ].compactMap { $0 }
    }

    func appActivated() { lastActivation = ProcessInfo.processInfo.systemUptime }

    private func down(_ event: NSEvent) {
        closePress = nil
        dockPress = nil
        guard AXIsProcessTrusted(), settings.quitOnClose || settings.dockMinimize,
              let p = CGEvent(source: nil)?.location, let hit = elementAt(p) else { return }
        if settings.dockMinimize, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
           let app = dockApp(hit) {
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
            dockPress = (app, front && lastActivation < event.timestamp, p, event.timestamp)
            return
        }
        guard settings.quitOnClose, let (pid, w) = closeButton(hit),
              let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
              let id = app.bundleIdentifier, !settings.isExcluded(id) else { return }
        closePress = (pid, w, p)
    }

    private func up(_ event: NSEvent) {
        defer { closePress = nil; dockPress = nil }
        guard let p = CGEvent(source: nil)?.location else { return }
        if let d = dockPress {
            // A long press opens the Dock menu and a drag moves the icon.
            if event.timestamp - d.time < 0.5, isClick(from: d.at, to: p) { restorer.dockClicked(d.app, wasFront: d.wasFront) }
        } else if let c = closePress, isClick(from: c.at, to: p) {
            quitWhenClosed(c.pid, c.window)
        }
    }

    private func closeButton(_ hit: AXUIElement) -> (pid_t, AXUIElement)? {
        var e = hit
        for _ in 0..<3 {
            if attribute(e, kAXSubroleAttribute) as? String == kAXCloseButtonSubrole {
                guard let w = element(e, kAXWindowAttribute) ?? element(e, kAXParentAttribute) else { return nil }
                var pid: pid_t = 0
                return AXUIElementGetPid(e, &pid) == .success ? (pid, w) : nil
            }
            guard let parent = element(e, kAXParentAttribute) else { return nil }
            e = parent
        }
        return nil
    }

    private func dockApp(_ hit: AXUIElement) -> NSRunningApplication? {
        guard attribute(hit, kAXSubroleAttribute) as? String == "AXApplicationDockItem",
              let url = attribute(hit, kAXURLAttribute) as? URL else { return nil }
        let path = url.standardizedFileURL.path
        return NSWorkspace.shared.runningApplications.first { $0.bundleURL?.standardizedFileURL.path == path }
    }

    /// Waits up to 30 seconds for the window to go away (there may be a save prompt), then quits the app if none are left.
    private func quitWhenClosed(_ pid: pid_t, _ window: AXUIElement, tries: Int = 60) {
        guard tries > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return }
            guard let open = axWindows(pid), !open.contains(where: { CFEqual($0, window) }) else {
                return quitWhenClosed(pid, window, tries: tries - 1)
            }
            guard open.isEmpty else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {   // let the closing animation finish, then look once more
                guard axWindows(pid)?.isEmpty == true, openWindowCount(pid) == 0 else { return }
                log.debug("quit pid=\(pid)")
                app.terminate()
            }
        }
    }
}
