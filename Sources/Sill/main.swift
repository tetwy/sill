import AppKit
import Combine
import os
import SwiftUI

/// Debug lines are not written to disk. They only show up in a live `log stream`.
let log = Logger(subsystem: "com.tetwy.sill", category: "app")

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let restorer = WindowRestorer()
    private lazy var mouse = MouseWatcher(restorer: restorer)
    private lazy var keys = KeyWatcher(restorer: restorer)
    private var statusItem: NSStatusItem?
    private var window: NSWindow?
    private let microphone = Microphone()
    private var subscriptions = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ n: Notification) {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [self] n in
            mouse.appActivated()
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { keys.appActivated(app) }
        }
        center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [self] n in
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { restorer.appQuit(app.processIdentifier) }
        }
        mouse.start()
        keys.start()
        Backup.shared.start()
        Settings.shared.$muteKey.sink { [weak self] in self?.microphone.setEnabled($0) }.store(in: &subscriptions)
        Settings.shared.$menuBarIcon.combineLatest(microphone.$muted, microphone.$muteWorks)
            .sink { [weak self] in self?.showIcon($0, muted: $1, muteWorks: $2) }.store(in: &subscriptions)
        if !AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) { showSettings() }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { showSettings(); return false }

    func applicationWillTerminate(_ n: Notification) {
        microphone.setEnabled(false)
        Backup.shared.stop()
    }

    /// A muted microphone always shows, even when the user hides Sill's icon.
    private func showIcon(_ on: Bool, muted: Bool, muteWorks: Bool) {
        guard on || muted else { statusItem = nil; return }
        let item = statusItem ?? makeStatusItem()
        item.button?.image = !muted ? NSImage(systemSymbolName: "macwindow", accessibilityDescription: "Sill")
            : muteWorks ? NSImage(systemSymbolName: "mic.slash.fill", accessibilityDescription: L("Microphone muted", "Mikrofon kapalı"))
            : NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: L("This microphone can't be muted", "Bu mikrofon susturulamıyor"))
    }

    private func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            menu.addItem(withTitle: L("Accessibility Access Needed…", "Erişilebilirlik İzni Gerekiyor…"), action: #selector(openAccess), keyEquivalent: "")
            menu.addItem(.separator())
        }
        if microphone.enabled {
            menu.addItem(withTitle: microphone.muted ? L("Unmute Microphone", "Mikrofonu Aç") : L("Mute Microphone", "Mikrofonu Sustur"),
                         action: #selector(toggleMicrophone), keyEquivalent: "")
            menu.addItem(.separator())
        }
        let backup = Backup.shared
        if backup.enabled || backup.activity != nil {
            let title = backup.activity ?? (backup.problem != nil ? L("Backup Needs Attention…", "Yedekte Sorun Var…") : L("Back Up Now", "Şimdi Yedekle"))
            let item = menu.addItem(withTitle: title, action: backup.activity != nil ? nil : backup.problem != nil ? #selector(showSettings) : #selector(backUpNow), keyEquivalent: "")
            item.isEnabled = backup.activity == nil
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: L("Settings…", "Ayarlar…"), action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: L("Quit Sill", "Sill'den Çık"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for i in menu.items where i.action != #selector(NSApplication.terminate(_:)) { i.target = self }
    }

    @objc private func toggleMicrophone() { microphone.toggle() }

    @objc private func backUpNow() { Backup.shared.run() }

    @objc private func openAccess() { openAccessibilitySettings() }

    @objc func showSettings() {
        if window == nil { window = makeSettingsWindow() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Never visible, but without an Edit menu ⌘V and the like do nothing in text fields.
func makeMainMenu() -> NSMenu {
    let edit = NSMenu(title: L("Edit", "Düzen"))
    edit.addItem(withTitle: L("Cut", "Kes"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: L("Copy", "Kopyala"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: L("Paste", "Yapıştır"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: L("Select All", "Tümünü Seç"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    let main = NSMenu()
    main.addItem(NSMenuItem())
    let item = NSMenuItem()
    item.submenu = edit
    main.addItem(item)
    return main
}

func makeSettingsWindow(preview: Bool = false) -> NSWindow {
    let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(preview: preview)))
    w.title = "Sill"
    w.styleMask = [.titled, .closable]
    w.isReleasedWhenClosed = false
    w.center()
    return w
}

if CommandLine.arguments.contains("--status") {
    print("accessibility:", AXIsProcessTrusted(), "| spaces:", visibleSpaces() != nil, "| show desktop:", canShowDesktop,
          "| login:", Settings.shared.launchAtLogin, "| mute key:", Settings.shared.muteKey)
    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
        print(app.localizedName ?? "?", "open windows:", openWindowCount(app.processIdentifier))
    }
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

#if DEBUG
// swift run Sill --snapshot out.png: draws the settings window to a file for the README.
if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > i + 1 {
    let w = makeSettingsWindow(preview: true)
    w.orderFrontRegardless()
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        let v = w.contentView!.superview!, rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
        v.cacheDisplay(in: v.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
        exit(0)
    }
    app.run()
}
#endif

// Two copies would react to every click twice.
if let id = Bundle.main.bundleIdentifier,
   let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current }) {
    other.activate()
    exit(0)
}

app.mainMenu = makeMainMenu()
let delegate = AppDelegate()
app.delegate = delegate
// killall and logout scripts send SIGTERM, which would otherwise leave the microphone muted.
signal(SIGTERM, SIG_IGN)
let terminate = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
terminate.setEventHandler { app.terminate(nil) }
terminate.resume()
app.run()
