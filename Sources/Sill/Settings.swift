import AppKit
import ServiceManagement
import SillCore

/// Picks Turkish when it is the user's first language, English otherwise.
func L(_ en: String, _ tr: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("tr") == true ? tr : en
}

final class Settings: ObservableObject {
    static let shared = Settings()
    private let store = UserDefaults.standard

    @Published var quitOnClose: Bool { didSet { store.set(quitOnClose, forKey: "quitOnClose") } }
    @Published var restoreOnSwitch: Bool { didSet { store.set(restoreOnSwitch, forKey: "restoreOnSwitch") } }
    @Published var dockMinimize: Bool { didSet { store.set(dockMinimize, forKey: "dockMinimize") } }
    @Published var finderCut: Bool { didSet { store.set(finderCut, forKey: "finderCut") } }
    @Published var optionE: Bool { didSet { store.set(optionE, forKey: "optionE") } }
    @Published var optionD: Bool { didSet { store.set(optionD, forKey: "optionD") } }
    @Published var muteKey: Bool { didSet { store.set(muteKey, forKey: "muteKey") } }
    @Published var menuBarIcon: Bool { didSet { store.set(menuBarIcon, forKey: "menuBarIcon") } }
    @Published var excluded: [String] { didSet { store.set(excluded, forKey: "excluded") } }

    private init() {
        // Versions before 1.1 kept a text file and had every shortcut on. Carry both over once.
        let file = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Sill/haric.txt")
        if store.object(forKey: "excluded") == nil, let text = try? String(contentsOf: file, encoding: .utf8) {
            store.set(["com.anthropic.claudefordesktop"] + ExcludedApps.parse(text), forKey: "excluded")
            store.set(true, forKey: "optionE")
            store.set(true, forKey: "optionD")
        }
        // Option-E and Option-D type characters on many keyboard layouts, and the mute key replaces Dictation, so new users opt in.
        store.register(defaults: ["quitOnClose": true, "restoreOnSwitch": true, "dockMinimize": true, "finderCut": true,
                                  "optionE": false, "optionD": false, "muteKey": false, "menuBarIcon": true, "excluded": [String]()])
        quitOnClose = store.bool(forKey: "quitOnClose")
        restoreOnSwitch = store.bool(forKey: "restoreOnSwitch")
        dockMinimize = store.bool(forKey: "dockMinimize")
        finderCut = store.bool(forKey: "finderCut")
        optionE = store.bool(forKey: "optionE")
        optionD = store.bool(forKey: "optionD")
        muteKey = store.bool(forKey: "muteKey")
        menuBarIcon = store.bool(forKey: "menuBarIcon")
        excluded = store.stringArray(forKey: "excluded") ?? []
    }

    func isExcluded(_ id: String) -> Bool { ExcludedApps.always.contains(id) || excluded.contains(id) }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do { try newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
            catch { NSAlert(error: error).runModal() }
        }
    }
}
