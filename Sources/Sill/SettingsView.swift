import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    /// Hides the permission notice in README screenshots.
    var preview = false
    @State private var trusted = AXIsProcessTrusted()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView {
            general.tabItem { Label(L("General", "Genel"), systemImage: "macwindow") }
            BackupView().tabItem { Label(L("Backup", "Yedek"), systemImage: "externaldrive") }
        }
        .frame(width: 480, height: 680)
        .onReceive(timer) { _ in trusted = AXIsProcessTrusted() }
    }

    private var general: some View {
        Form {
            if !trusted && !preview {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        Label(L("Sill needs Accessibility access to see window buttons and shortcuts.",
                                "Sill'in pencere düğmelerini ve kısayolları görebilmesi için Erişilebilirlik izni gerekiyor."),
                              systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Spacer()
                        Button(L("Open Settings", "Ayarları Aç"), action: openAccessibilitySettings)
                    }
                }
            }
            Section(L("Windows", "Pencereler")) {
                row(L("Red button quits the app", "Kırmızı düğme uygulamayı kapatsın"),
                    L("Only when its last window closes.", "Yalnız son penceresi kapanınca."), $settings.quitOnClose)
                row(L("Command-Tab brings windows back", "Command-Tab pencereyi geri getirsin"),
                    L("Restores minimized windows, or opens one if there are none.", "Küçültülmüş pencereyi açar, hiç yoksa yenisini açtırır."), $settings.restoreOnSwitch)
                row(L("Click the Dock icon to minimize", "Dock simgesine tıklayınca küçülsün"),
                    L("Click the front app's icon. Click again to restore.", "Öndeki uygulamanın simgesine tıkla. Bir daha tıklayınca geri gelir."), $settings.dockMinimize)
            }
            Section(L("Shortcuts", "Kısayollar")) {
                row(L("Cut and paste files in Finder", "Finder'da dosya kes ve yapıştır"), "⌘X, ⌘V", $settings.finderCut)
                row(L("Open a Finder window", "Finder penceresi aç"), "⌥E", $settings.optionE)
                row(L("Show the desktop", "Masaüstünü göster"), "⌥D", $settings.optionD)
                row(L("Mute the microphone", "Mikrofonu sustur"),
                    L("Dictation key (F5). Replaces Dictation. Shows a menu bar icon while muted.",
                      "Dikte tuşu (F5). Diktenin yerine geçer. Susturulmuşken menü çubuğunda simge görünür."), $settings.muteKey)
            }
            Section(L("Never quit these apps", "Bu uygulamalar kapanmasın")) {
                ForEach(settings.excluded, id: \.self) { id in
                    HStack {
                        Text(appName(id))
                        Spacer()
                        Button { settings.excluded.removeAll { $0 == id } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(L("Remove \(appName(id))", "\(appName(id)) uygulamasını çıkar"))
                    }
                }
                Button(L("Add App…", "Uygulama Ekle…"), action: addApp)
            }
            Section(L("General", "Genel")) {
                Toggle(L("Open at login", "Oturum açılınca başlat"), isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
                row(L("Show in menu bar", "Menü çubuğunda göster"),
                    L("If hidden, open Sill again to see this window.", "Gizliyse bu pencere için Sill'i yeniden aç."), $settings.menuBarIcon)
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ title: String, _ detail: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            Text(title)
            Text(detail)
        }
    }

    private func appName(_ id: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            .map { FileManager.default.displayName(atPath: $0.path) } ?? id
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier,
              !settings.isExcluded(id) else { return }
        settings.excluded.append(id)
    }
}

func openAccessibilitySettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
}
