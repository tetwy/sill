import AppKit

/// Minimizes windows from the Dock and brings them back, from the Dock or with Command-Tab.
final class WindowRestorer {
    /// Windows minimized together by one Dock click. They come back together too.
    private var together: [pid_t: [AXUIElement]] = [:]

    func dockClicked(_ app: NSRunningApplication, wasFront: Bool) {
        let pid = app.processIdentifier
        let open = (axWindows(pid) ?? []).filter { !isMinimized($0) && attribute($0, "AXFullScreen") as? Bool != true }
        guard wasFront, !open.isEmpty else {
            // The Dock restores one window by itself. Bring back the ones that went down with it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.restoreTogether(pid) }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
            self.together[pid] = open
            open.forEach { setMinimized($0, true) }
        }
    }

    /// Called for the app chosen with Command-Tab. Does nothing if it already has a visible window.
    func switched(to app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard app.activationPolicy == .regular, let all = axWindows(pid) else { return }
        if all.isEmpty { return openWindow(app) }
        // When a window is open on another desktop, macOS switches to that desktop on its own.
        guard let first = all.first, all.allSatisfy(isMinimized), openWindowCount(pid) <= all.count else { return }
        restoreTogether(pid)
        setMinimized(first, false)
        AXUIElementPerformAction(first, kAXRaiseAction as CFString)
    }

    func appQuit(_ pid: pid_t) { together[pid] = nil }

    private func restoreTogether(_ pid: pid_t) {
        for w in together.removeValue(forKey: pid) ?? [] where isMinimized(w) { setMinimized(w, false) }
    }

    /// Same as clicking the Dock icon of an app that has no windows, most often Finder.
    private func openWindow(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {   // the window may just be late, so check again
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid, let url = app.bundleURL,
                  axWindows(pid)?.isEmpty == true, openWindowCount(pid) == 0 else { return }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
