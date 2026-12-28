import AppKit
import ApplicationServices

// MARK: Accessibility helpers

func attribute(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
}

func element(_ e: AXUIElement, _ name: String) -> AXUIElement? {
    guard let v = attribute(e, name), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
    return (v as! AXUIElement)
}

func elementAt(_ p: CGPoint) -> AXUIElement? {
    let system = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(system, 0.5)
    var e: AXUIElement?
    return AXUIElementCopyElementAtPosition(system, Float(p.x), Float(p.y), &e) == .success ? e : nil
}

/// Windows on this desktop, minimized ones included. Nil means they couldn't be read, and then nothing gets closed.
func axWindows(_ pid: pid_t) -> [AXUIElement]? {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 1)
    var v: CFTypeRef?
    let s = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v)
    if s == .noValue { return [] }
    guard s == .success, let list = v as? [AXUIElement] else { return nil }
    return list.filter { attribute($0, kAXRoleAttribute) as? String == kAXWindowRole }
}

func isMinimized(_ w: AXUIElement) -> Bool { attribute(w, kAXMinimizedAttribute) as? Bool == true }

@discardableResult func setMinimized(_ w: AXUIElement, _ on: Bool) -> AXError {
    AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, on ? kCFBooleanTrue : kCFBooleanFalse)
}

// MARK: Private macOS functions

// Accessibility doesn't list windows on other desktops (Spaces), so those are counted separately.
// There is no public API for this. If macOS drops these functions, Sill assumes a window exists and quits nothing.
private typealias ConnectionF = @convention(c) () -> Int32
private typealias SpacesF = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
private typealias DisplaysF = @convention(c) (Int32) -> Unmanaged<CFArray>?
private typealias DockF = @convention(c) (CFString, Int32) -> Void
private let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
private let connection = dlsym(sky, "CGSMainConnectionID").map { unsafeBitCast($0, to: ConnectionF.self) }
private let spaces = dlsym(sky, "CGSCopySpacesForWindows").map { unsafeBitCast($0, to: SpacesF.self) }
private let displays = dlsym(sky, "CGSCopyManagedDisplaySpaces").map { unsafeBitCast($0, to: DisplaysF.self) }
private let dockNotify = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CoreDockSendNotification")
    .map { unsafeBitCast($0, to: DockF.self) }

let canShowDesktop = dockNotify != nil
func showDesktop() { dockNotify?("com.apple.showdesktop.awake" as CFString, 0) }

func visibleSpaces() -> Set<Int>? {
    guard let connection, let displays,
          let list = displays(connection())?.takeRetainedValue() as? [[String: Any]] else { return nil }
    let ids = Set(list.compactMap { ($0["Current Space"] as? [String: Any])?["id64"] as? Int })
    return ids.isEmpty ? nil : ids
}

/// Normal windows that are really open, on screen or on another desktop.
/// A window that belongs to a visible desktop but isn't on screen is minimized or hidden, so it doesn't count.
func openWindowCount(_ pid: pid_t) -> Int {
    let visible = visibleSpaces()
    guard let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return 1 }
    return list.filter { w in
        guard (w[kCGWindowOwnerPID as String] as? pid_t) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
              ((w[kCGWindowAlpha as String] as? Double) ?? 1) > 0.01,
              let b = w[kCGWindowBounds as String] as? [String: Double], (b["Width"] ?? 0) > 80, (b["Height"] ?? 0) > 80,
              let id = w[kCGWindowNumber as String] as? Int else { return false }
        if w[kCGWindowIsOnscreen as String] as? Bool == true { return true }
        guard let connection, let spaces, let visible else { return true }
        guard let on = spaces(connection(), 7, [id] as CFArray)?.takeRetainedValue() as? [Int], !on.isEmpty else { return false }
        return visible.isDisjoint(with: on)
    }.count
}
