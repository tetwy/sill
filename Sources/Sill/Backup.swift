import AppKit
import Combine
import Network
import Security
import SillCore

/// Encrypted daily backup to a folder the user picks. Runs the bundled restic, which only reads and writes local folders.
/// If that folder belongs to Google Drive, iCloud or similar, their own app does the uploading.
final class Backup: ObservableObject {
    static let shared = Backup()
    private let store = UserDefaults.standard

    @Published var enabled: Bool { didSet { store.set(enabled, forKey: "backupEnabled"); if enabled { check() } } }
    @Published var folders: [String] { didSet { store.set(folders, forKey: "backupFolders") } }
    @Published var hour: Int { didSet { store.set(hour, forKey: "backupHour") } }
    @Published private(set) var repository: String? { didSet { store.set(repository, forKey: "backupRepository") } }
    @Published private(set) var lastSuccess: Date? { didSet { store.set(lastSuccess, forKey: "backupLastSuccess") } }
    @Published private(set) var problem: String? { didSet { store.set(problem, forKey: "backupProblem") } }
    /// What is happening right now, or nil when idle.
    @Published private(set) var activity: String?

    private var lastAttempt: Date?
    private var timer: Timer?
    private var process: Process?
    private let queue = DispatchQueue(label: "com.tetwy.sill.backup", qos: .utility)
    private let network = NWPathMonitor()

    private init() {
        store.register(defaults: ["backupHour": 13])
        enabled = store.bool(forKey: "backupEnabled")
        folders = store.stringArray(forKey: "backupFolders") ?? []
        hour = store.integer(forKey: "backupHour")
        repository = store.string(forKey: "backupRepository")
        lastSuccess = store.object(forKey: "backupLastSuccess") as? Date
        problem = store.string(forKey: "backupProblem")
    }

    func start() {
        network.start(queue: .main)
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.check() }
        timer?.tolerance = 60
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in self?.check() }
    }

    func stop() { process?.terminate() }

    private func check() {
        guard enabled, repository != nil, !folders.isEmpty, activity == nil,
              BackupPlan.isDue(hour: hour, lastSuccess: lastSuccess, lastAttempt: lastAttempt, now: Date()) else { return }
        // On a phone's hotspot or in Low Data Mode, a cloud folder would upload the backup over mobile data.
        let path = network.currentPath
        guard !path.isExpensive, !path.isConstrained else { return }
        run()
    }

    func run() {
        guard let repository, !folders.isEmpty, activity == nil else { return }
        guard let password = Keychain.read() else {
            problem = L("The backup password isn't in the Keychain. Connect the backup again.", "Yedek parolası Anahtar Zinciri'nde yok. Yedeği yeniden bağla.")
            return
        }
        lastAttempt = Date()
        activity = L("Backing up…", "Yedekleniyor…")
        let folders = folders
        let present = folders.filter { FileManager.default.fileExists(atPath: $0) }
        let prune = Calendar.current.component(.weekday, from: Date()) == 1
        queue.async { [self] in
            let awake = ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled, reason: "Backup")
            defer { ProcessInfo.processInfo.endActivity(awake) }
            // Clears locks left by a run that was cut off. Locks in use are kept.
            _ = restic(["unlock"], repository, password)
            let r = restic(BackupPlan.backupArguments(present), repository, password)
            var failure = BackupPlan.failure(code: r.code, output: r.output)
            let saved = failure == nil || failure == .someFilesUnreadable
            if failure == nil {
                let f = restic(BackupPlan.forgetArguments(prune: prune), repository, password)
                failure = BackupPlan.failure(code: f.code, output: f.output)
            }
            var text = failure.map(describe)
            if text == nil, present.count < folders.count {
                text = L("Some folders no longer exist and were skipped.", "Artık bulunmayan klasörler atlandı.")
            }
            DispatchQueue.main.async { [self] in
                if saved { lastSuccess = Date() }
                problem = text
                activity = nil
            }
        }
    }

    /// Opens an existing backup, or makes a new one in the folder. The password is saved only if it works.
    func connect(to folder: String, password: String, done: @escaping (String?) -> Void) {
        let target = Self.repository(in: folder)
        activity = L("Connecting…", "Bağlanıyor…")
        queue.async { [self] in
            let r = restic(target.exists ? ["cat", "config", "--json"] : ["init", "--json"], target.path, password)
            let failure = BackupPlan.failure(code: r.code, output: r.output)
            DispatchQueue.main.async { [self] in
                activity = nil
                if let failure { return done(describe(failure)) }
                guard Keychain.save(password) else {
                    return done(L("The password couldn't be saved in the Keychain.", "Parola Anahtar Zinciri'ne kaydedilemedi."))
                }
                repository = target.path
                lastSuccess = nil
                lastAttempt = nil
                problem = nil
                done(nil)
            }
        }
    }

    /// Forgets the connection. The backup itself stays where it is.
    func disconnect() {
        Keychain.delete()
        enabled = false
        repository = nil
        lastSuccess = nil
        problem = nil
    }

    func restore(to folder: String, done: @escaping (String?) -> Void) {
        guard let repository, activity == nil else { return }
        guard let password = Keychain.read() else {
            return done(L("The backup password isn't in the Keychain. Connect the backup again.", "Yedek parolası Anahtar Zinciri'nde yok. Yedeği yeniden bağla."))
        }
        activity = L("Restoring…", "Geri yükleniyor…")
        queue.async { [self] in
            let r = restic(["restore", "latest", "--json", "--quiet", "--tag", "sill", "--target", folder], repository, password)
            let failure = BackupPlan.failure(code: r.code, output: r.output)
            DispatchQueue.main.async { [self] in
                activity = nil
                done(failure.map(describe))
            }
        }
    }

    /// Accepts either a restic repository or the folder that should hold one.
    static func repository(in folder: String) -> (path: String, exists: Bool) {
        func isRepository(_ p: String) -> Bool {
            ["config", "data", "keys"].allSatisfy { FileManager.default.fileExists(atPath: p + "/" + $0) }
        }
        if isRepository(folder) { return (folder, true) }
        let own = folder + "/Sill Backup"
        return (own, isRepository(own))
    }

    private func restic(_ arguments: [String], _ repository: String, _ password: String) -> (code: Int32, output: String) {
        guard let tool = Bundle.main.url(forResource: "restic", withExtension: nil) else {
            return (1, L("restic is missing from the app.", "Uygulamada restic yok."))
        }
        let p = Process(), input = Pipe(), output = Pipe()
        p.executableURL = tool
        p.arguments = arguments
        p.environment = ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin", "TMPDIR": NSTemporaryDirectory(), "RESTIC_REPOSITORY": repository]
        p.standardInput = input
        p.standardOutput = output
        p.standardError = output
        do { try p.run() } catch { return (1, error.localizedDescription) }
        DispatchQueue.main.async { self.process = p }
        // Through a pipe, so the password never shows up in the process list.
        try? input.fileHandleForWriting.write(contentsOf: Data((password + "\n").utf8))
        try? input.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        DispatchQueue.main.async { self.process = nil }
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    private func describe(_ failure: BackupPlan.Failure) -> String {
        switch failure {
        case .wrongPassword: L("Wrong password.", "Parola yanlış.")
        case .repositoryMissing: L("The backup folder can't be found. Is the disk connected or the cloud app open?",
                                   "Yedek klasörü bulunamadı. Disk takılı mı, bulut uygulaması açık mı?")
        case .locked: L("Another program is using this backup.", "Bu yedeği başka bir program kullanıyor.")
        case .someFilesUnreadable: L("Backed up, but some files couldn't be read.", "Yedeklendi, ama bazı dosyalar okunamadı.")
        case .other(let text): text
        }
    }
}

private enum Keychain {
    private static let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword,
                                                kSecAttrService: "com.tetwy.sill.backup", kSecAttrAccount: "backup"]

    static func read() -> String? {
        var result: CFTypeRef?
        let query = item.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func save(_ password: String) -> Bool {
        delete()
        return SecItemAdd(item.merging([kSecValueData: Data(password.utf8)]) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    static func delete() { SecItemDelete(item as CFDictionary) }
}
