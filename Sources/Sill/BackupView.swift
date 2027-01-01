import SillCore
import SwiftUI

struct BackupView: View {
    @ObservedObject var backup = Backup.shared
    @State private var pending: Pending?
    @State private var message: String?

    struct Pending: Identifiable {
        let folder: String, exists: Bool
        var id: String { folder }
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $backup.enabled) {
                    Text(L("Back up every day", "Her gün yedekle"))
                    Text(L("Encrypted with your password. Skipped on a phone hotspot or in Low Data Mode.",
                           "Parolanla şifrelenir. Telefon internetinde ve Düşük Veri Modu'nda beklenir."))
                }
                .disabled(backup.repository == nil || backup.folders.isEmpty)
                Picker(L("Time", "Saat"), selection: $backup.hour) {
                    ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
                }
            }
            Section {
                ForEach(backup.folders, id: \.self) { path in
                    HStack {
                        Text(short(path)).lineLimit(1).truncationMode(.middle).help(path)
                        Spacer()
                        Button { backup.folders.removeAll { $0 == path } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(L("Remove \(short(path))", "\(short(path)) klasörünü çıkar"))
                    }
                }
                Button(L("Add Folder…", "Klasör Ekle…"), action: addFolders)
            } header: { Text(L("What to back up", "Yedeklenecekler")) } footer: {
                Text(L("Skips folders that can be downloaded again, such as node_modules.", "node_modules gibi yeniden indirilebilen klasörler atlanır."))
            }
            Section {
                if let repository = backup.repository {
                    HStack {
                        Text(short(repository)).lineLimit(1).truncationMode(.middle).help(repository)
                        Spacer()
                        Button(L("Disconnect", "Bağlantıyı Kes")) { backup.disconnect() }.disabled(backup.activity != nil)
                    }
                } else {
                    Button(L("Choose Folder…", "Klasör Seç…"), action: chooseDestination).disabled(backup.activity != nil)
                }
            } header: { Text(L("Where to keep it", "Yedeğin yeri")) } footer: {
                Text(L("Use an external disk or your own cloud folder, such as Google Drive or iCloud Drive. Sill never sees your cloud account.",
                       "Harici disk ya da kendi bulut klasörünü seç (Google Drive, iCloud Drive gibi). Sill bulut hesabını görmez."))
            }
            if backup.repository != nil {
                Section {
                    LabeledContent(L("Last backup", "Son yedek")) {
                        if let activity = backup.activity { HStack { ProgressView().controlSize(.small); Text(activity) } }
                        else if let date = backup.lastSuccess { Text(date, format: .dateTime.day().month().hour().minute()) }
                        else { Text(L("Not yet", "Henüz yok")) }
                    }
                    if let problem = backup.problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    HStack {
                        Button(L("Back Up Now", "Şimdi Yedekle")) { backup.run() }.disabled(backup.folders.isEmpty)
                        Button(L("Restore Last Backup…", "Son Yedeği Geri Yükle…"), action: restore)
                    }
                    .disabled(backup.activity != nil)
                } footer: {
                    Text(L("Keeps the last 7 days, 4 weeks and 6 months. Older backups are deleted. Your cloud app may still be uploading after a backup ends.",
                           "Son 7 gün, 4 hafta ve 6 ay saklanır, daha eskiler silinir. Yedek bittikten sonra bulut uygulaması yüklemeyi sürdürüyor olabilir."))
                }
            }
        }
        .formStyle(.grouped)
        .sheet(item: $pending) { PasswordSheet(pending: $0) }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {}
    }

    private func short(_ path: String) -> String { (path as NSString).abbreviatingWithTildeInPath }

    private func panel(_ prompt: String, multiple: Bool = false) -> [String] {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.canCreateDirectories = true
        p.allowsMultipleSelection = multiple
        p.prompt = prompt
        return p.runModal() == .OK ? p.urls.map(\.path) : []
    }

    private func addFolders() {
        for path in panel(L("Add", "Ekle"), multiple: true) where !backup.folders.contains(path) {
            if let r = backup.repository, BackupPlan.contains(path, r) { message = overlap } else { backup.folders.append(path) }
        }
    }

    private func chooseDestination() {
        guard let folder = panel(L("Choose", "Seç")).first else { return }
        let target = Backup.repository(in: folder)
        if backup.folders.contains(where: { BackupPlan.contains($0, target.path) }) { message = overlap; return }
        pending = Pending(folder: folder, exists: target.exists)
    }

    private var overlap: String {
        L("The backup can't be kept inside a folder it backs up.", "Yedek, yedeklenen bir klasörün içinde tutulamaz.")
    }

    private func restore() {
        guard let folder = panel(L("Restore Here", "Buraya Geri Yükle")).first else { return }
        let items = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        guard items.allSatisfy({ $0 == ".DS_Store" }) else {
            message = L("Choose an empty folder, so nothing gets overwritten.", "Hiçbir şeyin üzerine yazılmasın diye boş bir klasör seç.")
            return
        }
        backup.restore(to: folder) { error in
            if let error { message = error } else { NSWorkspace.shared.open(URL(fileURLWithPath: folder)) }
        }
    }
}

private struct PasswordSheet: View {
    let pending: BackupView.Pending
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var again = ""
    @State private var error: String?
    @State private var busy = false

    private var ready: Bool { !busy && !password.isEmpty && (pending.exists || (password.count >= 8 && password == again)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(pending.exists ? L("Connect to the existing backup", "Var olan yedeğe bağlan") : L("Choose a backup password", "Yedek parolası belirle"))
                .font(.headline)
            Text(pending.exists ? L("Enter the password this backup was made with.", "Bu yedeğin oluşturulduğu parolayı yaz.")
                 : L("Write it down somewhere other than this Mac. Without it, nobody can open the backup, and it can't be reset.",
                     "Bu Mac'ten başka bir yere de yaz. Parola olmadan yedeği kimse açamaz ve parola sıfırlanamaz."))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            SecureField(pending.exists ? L("Password", "Parola") : L("Password (at least 8 characters)", "Parola (en az 8 karakter)"), text: $password)
            if !pending.exists {
                SecureField(L("Password again", "Parola tekrar"), text: $again)
                if !again.isEmpty, again != password { Text(L("The passwords don't match.", "Parolalar aynı değil.")).foregroundStyle(.orange) }
            }
            if let error { Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                Button(L("Cancel", "Vazgeç"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
                Button(L("Connect", "Bağla")) {
                    busy = true
                    Backup.shared.connect(to: pending.folder, password: password) { result in
                        busy = false
                        error = result
                        if result == nil { dismiss() }
                    }
                }
                .keyboardShortcut(.defaultAction).disabled(!ready)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(20)
        .frame(width: 400)
    }
}
