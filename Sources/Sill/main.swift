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
    private var iconSetting: AnyCancellable?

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
        iconSetting = Settings.shared.$menuBarIcon.sink { [weak self] in self?.showIcon($0) }
        if !AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) { showSettings() }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { showSettings(); return false }

    private func showIcon(_ on: Bool) {
        guard on else { statusItem = nil; return }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: "Sill")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            menu.addItem(withTitle: L("Accessibility Access Needed…", "Erişilebilirlik İzni Gerekiyor…"), action: #selector(openAccess), keyEquivalent: "")
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: L("Settings…", "Ayarlar…"), action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: L("Quit Sill", "Sill'den Çık"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for i in menu.items where i.action != #selector(NSApplication.terminate(_:)) { i.target = self }
    }

    @objc private func openAccess() { openAccessibilitySettings() }

    @objc func showSettings() {
        if window == nil { window = makeSettingsWindow() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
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
    print("accessibility:", AXIsProcessTrusted(), "| spaces:", visibleSpaces() != nil, "| show desktop:", canShowDesktop)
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

let delegate = AppDelegate()
app.delegate = delegate
app.run()
