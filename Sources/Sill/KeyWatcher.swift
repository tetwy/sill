import AppKit
import SillCore

/// Listens for Sill's shortcuts and Command-Tab. Other keys pass straight through and nothing is stored.
final class KeyWatcher {
    private let settings = Settings.shared
    private let restorer: WindowRestorer
    private var tap: CFMachPort?
    private var tracker = CommandTabTracker()
    /// Pasteboard count right after a cut. If the pasteboard changes, the cut is forgotten.
    private var cutCount: Int?

    init(restorer: WindowRestorer) { self.restorer = restorer }

    /// Retries every 2 seconds until the user grants Accessibility access.
    func start() {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.flagsChanged.rawValue)
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard AXIsProcessTrusted(), let t = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, me in
                let watcher = Unmanaged<KeyWatcher>.fromOpaque(me!).takeUnretainedValue()
                return watcher.handle(type, event) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: me) else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.start() }
            return
        }
        tap = t
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
    }

    func appActivated(_ app: NSRunningApplication) {
        guard tracker.consume(), settings.restoreOnSwitch else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.restorer.switched(to: app) }
    }

    /// Returns true when the key was a Sill shortcut and must not reach the app.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let command = event.flags.contains(.maskCommand)
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .keyDown:
            let key = event.getIntegerValueField(.keyboardEventKeycode)
            tracker.keyDown(key, command: command)
            guard let s = shortcut(key: key, modifiers: Modifiers(event.flags)) else { return false }
            return run(s, repeated: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
        case .flagsChanged where tracker.modifiersChanged(command: command):
            let generation = tracker.generation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [self] in
                guard tracker.consume(generation: generation), settings.restoreOnSwitch,
                      let app = NSWorkspace.shared.frontmostApplication else { return }
                restorer.switched(to: app)
            }
        default: break
        }
        return false
    }

    private func run(_ s: Shortcut, repeated: Bool) -> Bool {
        switch s {
        case .openFinder:
            guard settings.optionE else { return false }
            if !repeated { DispatchQueue.main.async { NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser) } }
            return true
        case .showDesktop:
            guard settings.optionD, canShowDesktop else { return false }
            if !repeated { DispatchQueue.main.async { showDesktop() } }
            return true
        case .cut:
            guard settings.finderCut, !repeated, finderHasFiles() else { return false }
            let before = NSPasteboard.general.changeCount
            cutCount = nil
            send(KeyCode.c, .maskCommand)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                let now = NSPasteboard.general.changeCount
                if now != before { self.cutCount = now }
            }
            return true
        case .paste:
            guard settings.finderCut, !repeated, let cut = cutCount, finderHasFiles() else { return false }
            cutCount = nil
            guard cut == NSPasteboard.general.changeCount else { return false }
            send(KeyCode.v, [.maskCommand, .maskAlternate])   // Finder's own "Move Item Here"
            return true
        }
    }

    /// Finder is in front and the user isn't typing a file name or a search.
    private func finderHasFiles() -> Bool {
        guard let f = NSWorkspace.shared.frontmostApplication, f.bundleIdentifier == "com.apple.finder" else { return false }
        let app = AXUIElementCreateApplication(f.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.3)
        guard let e = element(app, kAXFocusedUIElementAttribute), let role = attribute(e, kAXRoleAttribute) as? String else { return false }
        return ![kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role)
    }

    private func send(_ key: Int64, _ flags: CGEventFlags) {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: down)
            e?.flags = flags
            e?.post(tap: .cgSessionEventTap)
        }
    }
}

private extension Modifiers {
    init(_ f: CGEventFlags) {
        self = []
        if f.contains(.maskCommand) { insert(.command) }
        if f.contains(.maskAlternate) { insert(.option) }
        if f.contains(.maskControl) { insert(.control) }
        if f.contains(.maskShift) { insert(.shift) }
    }
}
