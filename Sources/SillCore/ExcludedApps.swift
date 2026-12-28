import Foundation

public enum ExcludedApps {
    /// Finder can't be quit in a useful way, so it is never touched.
    public static let always: Set<String> = ["com.apple.finder"]

    /// Reads the plain text list used before Sill had a settings window: one bundle ID per line, # for comments.
    public static func parse(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }
}

/// A press that drifts this far before release is a drag, not a click.
public func isClick(from a: CGPoint, to b: CGPoint) -> Bool { hypot(a.x - b.x, a.y - b.y) < 16 }
