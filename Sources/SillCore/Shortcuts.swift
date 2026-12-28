import Foundation

/// The four modifiers Sill looks at. Caps Lock and Fn are ignored.
public struct Modifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let command = Modifiers(rawValue: 1)
    public static let option = Modifiers(rawValue: 2)
    public static let control = Modifiers(rawValue: 4)
    public static let shift = Modifiers(rawValue: 8)
}

public enum KeyCode {
    public static let d: Int64 = 2, x: Int64 = 7, c: Int64 = 8, v: Int64 = 9, e: Int64 = 14, tab: Int64 = 48, escape: Int64 = 53
}

public enum Shortcut: Equatable, Sendable {
    case openFinder, showDesktop, cut, paste
}

/// Maps a key press to one of Sill's shortcuts. Anything else returns nil and is left alone.
public func shortcut(key: Int64, modifiers: Modifiers) -> Shortcut? {
    switch (key, modifiers) {
    case (KeyCode.e, .option): .openFinder
    case (KeyCode.d, .option): .showDesktop
    case (KeyCode.x, .command): .cut
    case (KeyCode.v, .command): .paste
    default: nil
    }
}
