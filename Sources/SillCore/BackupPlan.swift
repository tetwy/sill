import Foundation

/// The decisions behind the daily backup, kept apart from files and processes so they can be tested.
public enum BackupPlan {
    /// Folders that can be downloaded or built again.
    public static let excludes = ["node_modules", ".venv", "venv", "__pycache__", ".next", ".build", ".DS_Store"]
    public static let retryDelay: TimeInterval = 3600

    /// True when today's (or yesterday's missed) run hasn't succeeded yet. After a failure it waits before trying again.
    public static func isDue(hour: Int, lastSuccess: Date?, lastAttempt: Date?, now: Date, calendar: Calendar = .current) -> Bool {
        if let lastAttempt, now.timeIntervalSince(lastAttempt) < retryDelay, now >= lastAttempt { return false }
        guard let lastSuccess else { return true }
        var slot = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now)!
        if slot > now { slot = calendar.date(byAdding: .day, value: -1, to: slot)! }
        return lastSuccess < slot
    }

    /// A backup stored inside a folder it backs up would copy itself every day.
    public static func contains(_ folder: String, _ other: String) -> Bool {
        let a = URL(fileURLWithPath: folder).standardizedFileURL.pathComponents
        let b = URL(fileURLWithPath: other).standardizedFileURL.pathComponents
        return b.starts(with: a)
    }

    public static func backupArguments(_ folders: [String]) -> [String] {
        ["backup", "--json", "--quiet", "--tag", "sill"] + excludes.flatMap { ["--exclude", $0] } + ["--"] + folders
    }

    /// Only touches snapshots Sill made, so a repository shared with other tools keeps theirs.
    public static func forgetArguments(prune: Bool) -> [String] {
        ["forget", "--json", "--quiet", "--tag", "sill", "--group-by", "host",
         "--keep-daily", "7", "--keep-weekly", "4", "--keep-monthly", "6"] + (prune ? ["--prune", "--max-unused", "20%"] : [])
    }

    public enum Failure: Equatable {
        case wrongPassword, repositoryMissing, locked, someFilesUnreadable, other(String)
    }

    /// Turns restic's exit code and output into something the settings window can explain.
    public static func failure(code: Int32, output: String) -> Failure? {
        switch code {
        case 0: return nil
        case 3: return .someFilesUnreadable
        case 10: return .repositoryMissing
        case 11: return .locked
        case 12: return .wrongPassword
        default:
            for line in output.split(separator: "\n").reversed() {
                if let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                   let message = json["message"] as? String { return .other(message) }
            }
            return .other(output.split(separator: "\n").last.map(String.init) ?? "restic: \(code)")
        }
    }
}
