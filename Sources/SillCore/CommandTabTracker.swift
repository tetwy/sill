import Foundation

/// Follows the Command-Tab switcher: Tab opens it, Escape cancels it, releasing Command picks an app.
public struct CommandTabTracker: Sendable {
    /// How long after the release an activated app still counts as chosen with Command-Tab.
    public static let window: TimeInterval = 1.5
    private var switching = false
    private var deadline = Date.distantPast
    public private(set) var generation = 0

    public init() {}

    public mutating func keyDown(_ key: Int64, command: Bool) {
        guard command else { return }
        if key == KeyCode.tab { switching = true } else if key == KeyCode.escape { switching = false }
    }

    /// Returns true when the switcher was open and Command has just been released.
    public mutating func modifiersChanged(command: Bool, now: Date = Date()) -> Bool {
        guard switching, !command else { return false }
        switching = false
        deadline = now.addingTimeInterval(Self.window)
        generation += 1
        return true
    }

    /// True once per switch, for the app that came to the front because of it.
    public mutating func consume(now: Date = Date()) -> Bool {
        guard switching || now < deadline else { return false }
        deadline = .distantPast
        return true
    }

    /// Fallback for choosing the app that was already in front, which sends no activation event.
    public mutating func consume(generation: Int, now: Date = Date()) -> Bool {
        guard generation == self.generation, now < deadline else { return false }
        deadline = .distantPast
        return true
    }
}
