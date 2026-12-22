import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct UninstallerModule: View {
    @ViewState private var tab = 0
    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text(L("Apps", "Apps")).tag(0)
                Text("Homebrew").tag(1)
                Text(L("Pacotes .pkg", ".pkg packages")).tag(2)
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 380).padding(.top, 12)
            switch tab {
            case 0: UninstallerView()
            case 1: ScrollView { BrewCard().padding(20) }
            default: ScrollView { ReceiptsCard().padding(20) }
            }
        }
    }
}

struct BrewCard: View {
    @ViewState private var packages: [PackageInventory.BrewPackage]?
    @ViewState private var working = false
    @ViewState private var message: String?
    @ViewState private var confirmCleanup = false
    @ViewState private var removing: PackageInventory.BrewPackage?
    @ViewState private var revision = 0

    var body: some View {
        Card(title: "Homebrew", symbol: "mug") {
            if PackageInventory.brewPath == nil {
                Text(L("O Homebrew não está instalado neste Mac.", "Homebrew isn't installed on this Mac.")).foregroundStyle(.secondary)
            } else if let packages {
                let old = packages.reduce(0) { $0 + $1.oldVersionsBytes }
                Text(L("\(packages.count) pacotes, \(formatFileSize(packages.reduce(0) { $0 + $1.bytes })). Versões antigas: \(formatFileSize(old)).",
                       "\(packages.count) packages, \(formatFileSize(packages.reduce(0) { $0 + $1.bytes })). Old versions: \(formatFileSize(old))."))
                    .font(.callout)
                HStack {
                    Button(L("Limpar versões antigas e downloads (brew cleanup)", "Remove old versions and downloads (brew cleanup)")) { confirmCleanup = true }
                        .disabled(working)
                    if working { ProgressView().controlSize(.small) }
                }
                ForEach(packages) { p in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name + (p.isCask ? " (app)" : ""))
                            Text(p.versions.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(formatFileSize(p.bytes)).monospacedDigit().foregroundStyle(.secondary)
                        Button(L("Desinstalar", "Uninstall")) { removing = p }.controlSize(.small).disabled(working)
                    }
                }
            } else {
                ProgressView()
            }
            if let message { Text(message).font(.caption) }
        }
        .task(id: revision) { packages = await Task.detached(priority: .utility) { PackageInventory.brewPackages() }.value }
        .confirmationDialog(L("Rodar brew cleanup?", "Run brew cleanup?"), isPresented: $confirmCleanup) {
            Button(L("Limpar", "Clean"), role: .destructive) { run { _ = try PackageInventory.brewCleanup() } }
        } message: { Text(L("Apaga versões antigas e instaladores guardados pelo Homebrew. As versões em uso ficam.", "Deletes old versions and installers kept by Homebrew. Versions in use stay.")) }
        .confirmationDialog(L("Desinstalar \(removing?.name ?? "")?", "Uninstall \(removing?.name ?? "")?"),
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { p in
            Button(L("Desinstalar", "Uninstall"), role: .destructive) { run { try PackageInventory.brewUninstall(p) } }
        } message: { _ in Text(L("O Homebrew recusa se outro pacote depender deste.", "Homebrew refuses if another package depends on it.")) }
    }

    private func run(_ body: @escaping @Sendable () throws -> Void) {
        working = true
        Task {
            let error = await Task.detached { () -> String? in do { try body(); return nil } catch { return "\(error)" } }.value
            message = error ?? L("Feito.", "Done.")
            working = false
            revision += 1
        }
    }
}

struct ReceiptsCard: View {
    @ViewState private var receipts: [PackageInventory.Receipt]?

    var body: some View {
        Card(title: L("Pacotes instalados por .pkg", "Packages installed by .pkg"), symbol: "shippingbox") {
            Text(L("Registros que instaladores .pkg deixam no macOS. Quando o app já foi apagado, o registro e alguns arquivos podem ter sobrado. Esquecer o registro exige senha: copie o comando para o Terminal.",
                   "Records .pkg installers leave in macOS. When the app was already deleted, the record and some files may remain. Forgetting the record needs a password: copy the command into Terminal."))
                .font(.callout).foregroundStyle(.secondary)
            if let receipts {
                if receipts.isEmpty { Text(L("Nenhum pacote de terceiros.", "No third-party packages.")).foregroundStyle(.secondary) }
                ForEach(receipts) { r in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(r.id)
                                if r.appMissing {
                                    Text(L("app removido", "app removed")).font(.caption2).padding(.horizontal, 5).background(Capsule().fill(.orange.opacity(0.2)))
                                }
                            }
                            Text("\(r.version) · \(r.installed?.formatted(date: .abbreviated, time: .omitted) ?? "—") · \(r.fileCount) \(L("arquivos", "files")) · \(r.location)")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        if r.appMissing {
                            Button(L("Copiar comando", "Copy command")) {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(r.forgetCommand, forType: .string)
                            }.controlSize(.small)
                        }
                    }
                }
            } else {
                ProgressView()
            }
        }
        .task { receipts = await Task.detached(priority: .utility) { PackageInventory.receipts() }.value }
    }
}
