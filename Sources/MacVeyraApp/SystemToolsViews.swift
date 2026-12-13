import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct LabView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var kernel: String?
    @ViewState private var pageSize: UInt64?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Kernel e hardware", "Kernel and hardware"), symbol: "cpu") {
                    LabeledContent(L("Mac", "Mac"), value: model.info.model)
                    LabeledContent(L("macOS e build", "macOS and build"), value: "\(model.info.macOS) (\(model.info.build))")
                    LabeledContent("Darwin / XNU", value: kernel ?? unavailable)
                    LabeledContent(L("Chip", "Chip"), value: model.info.chip)
                    LabeledContent(L("Núcleos lógicos", "Logical cores"), value: String(model.info.logicalCPUs))
                }
                Card(title: L("Memória virtual", "Virtual memory"), symbol: "memorychip") {
                    LabeledContent(L("Tamanho da página", "Page size"), value: pageSize.map { formatBytes($0) } ?? unavailable)
                    if let memory = model.memory {
                        LabeledContent(L("Memória comprimida", "Compressed memory"), value: formatBytes(memory.compressed))
                        LabeledContent(L("Cache de arquivos", "File cache"), value: formatBytes(memory.fileBacked))
                        LabeledContent(L("Swap em uso", "Swap used"), value: memory.swapUsed.map { formatBytes($0) } ?? unavailable)
                        LabeledContent(L("Páginas gravadas no swap", "Pages written to swap"), value: memory.swapouts.formatted())
                    } else {
                        Text(unavailable).foregroundStyle(.secondary)
                    }
                }
                Card(title: L("Proteções do sistema", "System protections"), symbol: "lock.shield") {
                    LabeledContent("SIP", value: status(model.security?.sip))
                    LabeledContent("FileVault", value: status(model.security?.fileVault))
                    LabeledContent("Gatekeeper", value: status(model.security?.gatekeeper))
                    Button(L("Abrir Benchmarks", "Open Benchmarks")) { model.selection = .benchmarks }
                        .buttonStyle(.link)
                }
            }
            .padding(20)
        }
        .task {
            let values = await Task.detached(priority: .utility) {
                (Sysctl.string("kern.osrelease"), MemoryProbe.pageSize())
            }.value
            guard !Task.isCancelled else { return }
            kernel = values.0
            pageSize = values.1
        }
    }

    private var unavailable: String { L("Indisponível", "Unavailable") }

    private func status(_ value: ProtectionState?) -> String {
        switch value {
        case .enabled: return L("Ativa", "On")
        case .disabled: return L("Desativada", "Off")
        default: return unavailable
        }
    }
}

struct UpdatesView: View {
    private enum Check: Equatable {
        case idle, checking, noRelease, current(String), newer(String), unknownVersion(String), unavailable
    }

    private struct Release: Decodable { let tag_name: String }
    @ViewState private var check = Check.idle

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Versão instalada", "Installed version"), symbol: "shippingbox") {
                    LabeledContent(AppIdentity.name, value: AppIdentity.displayVersion)
                }
                Card(title: L("Releases no GitHub", "GitHub releases"), symbol: "arrow.down.circle") {
                    Text(message).foregroundStyle(.secondary)
                    HStack {
                        Button(L("Verificar atualizações", "Check for updates")) { Task { await checkForUpdates() } }
                            .buttonStyle(.borderedProminent)
                            .disabled(check == .checking)
                        Link(L("Abrir releases", "Open releases"), destination: AppIdentity.releasesURL)
                        if check == .checking { ProgressView().controlSize(.small) }
                    }
                }
                MacOSReviewCard()
                SourceNewsCard()
                CreditsCard()
            }
            .padding(20)
        }
    }

    private var message: String {
        switch check {
        case .idle: return L("Consulte o GitHub para saber se há uma versão mais recente.", "Check GitHub for a newer version.")
        case .checking: return L("Consultando o GitHub…", "Checking GitHub…")
        case .noRelease: return L("Ainda não há um release estável publicado.", "No stable release has been published yet.")
        case .current(let version):
            return L("Nenhuma atualização disponível. Release publicado: \(version).",
                     "No update available. Published release: \(version).")
        case .newer(let version):
            return L("Nova versão disponível: \(version).", "New version available: \(version).")
        case .unknownVersion(let version):
            return L("Confira o release \(version) no GitHub.", "Review release \(version) on GitHub.")
        case .unavailable:
            return L("A consulta falhou. Tente novamente ou abra a página de releases.",
                     "The update check failed. Try again or open the releases page.")
        }
    }

    @MainActor
    private func checkForUpdates() async {
        check = .checking
        let path = "/repos" + AppIdentity.repositoryURL.path + "/releases/latest"
        let endpoint = URL(string: "https://api.github.com" + path)!
        var request = URLRequest(url: endpoint, timeoutInterval: 12)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 404:
                check = .noRelease
            case 200:
                let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
                let versionAndBuild = (tag.first == "v" ? String(tag.dropFirst()) : tag).components(separatedBy: "-build")
                guard versionAndBuild.count <= 2, let version = versionAndBuild.first,
                      let latest = MacOSVersion(string: version),
                      let installed = MacOSVersion(string: AppIdentity.version) else {
                    check = .unknownVersion(tag)
                    return
                }
                let latestBuild = versionAndBuild.count == 2 ? Int(versionAndBuild[1]) : 0
                guard let latestBuild, latestBuild >= 0 else {
                    check = .unknownVersion(tag)
                    return
                }
                let installedBuild = Int(AppIdentity.build) ?? 0
                let isNewer = latest > installed || (latest == installed && latestBuild > installedBuild)
                check = isNewer ? .newer(latest.description) : .current(latest.description)
            default:
                check = .unavailable
            }
        } catch { check = .unavailable }
    }
}

private struct InstalledApp: Identifiable, Sendable {
    let url: URL
    let name: String
    let bundleID: String
    let version: String?
    var id: URL { url }

    /// Apps da Apple instalados com o macOS e apps sem identificador não são removidos.
    var isRemovable: Bool { !bundleID.hasPrefix("com.apple.") }

    static func inventory() -> [InstalledApp] {
        let manager = FileManager.default
        let roots = manager.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
        let apps = roots.flatMap { root in
            (try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: Array(keys),
                                              options: [.skipsHiddenFiles])) ?? []
        }
        return apps.compactMap { url -> InstalledApp? in
            guard url.pathExtension == "app", let values = try? url.resourceValues(forKeys: keys),
                  values.isDirectory == true, values.isSymbolicLink == false,
                  let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
            let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                ?? url.deletingPathExtension().lastPathComponent
            return InstalledApp(url: url, name: name, bundleID: id,
                                version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

private struct AppDetails: Sendable {
    var appBytes: Int64
    var leftovers: [AppRemovalSupport.Leftover]
}

struct UninstallerView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var apps: [InstalledApp] = []
    @ViewState private var selectedID: URL?
    @ViewState private var search = ""
    @ViewState private var loading = true
    @ViewState private var refresh = 0
    @ViewState private var details: AppDetails?
    @ViewState private var excluded = Set<String>()
    @ViewState private var confirming = false
    @ViewState private var working: String?
    @ViewState private var message: String?
    @ViewState private var showAppManagementHint = false

    private var filtered: [InstalledApp] {
        apps.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
            || $0.bundleID.localizedCaseInsensitiveContains(search) }
    }

    private var selected: InstalledApp? { apps.first { $0.id == selectedID } }

    var body: some View {
        HSplitView {
            List(filtered, selection: $selectedID) { app in
                HStack(spacing: 8) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                        .resizable().frame(width: 20, height: 20)
                    Text(app.name)
                }
                .tag(app.id)
            }
            .frame(minWidth: 215, idealWidth: 240)
            .overlay {
                if loading { ProgressView() }
                else if filtered.isEmpty {
                    ContentUnavailableView(L("Nenhum app encontrado", "No apps found"), systemImage: "app.dashed")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let message {
                        Label(message, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    if showAppManagementHint {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(L("O macOS não deixou o DebloatCore mover o app. Ligue o DebloatCore em Gerenciamento de apps e tente de novo.",
                                    "macOS didn't let DebloatCore move the app. Turn DebloatCore on under App Management and try again."),
                                  systemImage: "lock.shield").foregroundStyle(.orange)
                            Button(L("Abrir Gerenciamento de apps", "Open App Management")) {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                        }
                    }
                    if let app = selected { detail(app) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .frame(minWidth: 320)
        }
        .searchable(text: $search, prompt: L("Buscar app", "Search apps"))
        .task(id: refresh) {
            loading = true
            let result = await Task.detached(priority: .utility) { InstalledApp.inventory() }.value
            guard !Task.isCancelled else { return }
            apps = result
            if !result.contains(where: { $0.id == selectedID }) { selectedID = result.first(where: \.isRemovable)?.id }
            loading = false
        }
        .task(id: selectedID) {
            details = nil
            excluded = []
            guard let app = selected else { return }
            let path = app.url.path, id = app.bundleID, name = app.name
            let d = await Task.detached(priority: .utility) {
                AppDetails(appBytes: CacheCleaner.allocatedSize(path), leftovers: AppRemovalSupport.leftovers(bundleID: id, appName: name))
            }.value
            guard !Task.isCancelled else { return }
            details = d
            excluded = Set(d.leftovers.filter(\.byNameOnly).map(\.path))
        }
    }

    @ViewBuilder private func detail(_ app: InstalledApp) -> some View {
        HStack(spacing: 14) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).font(.title2.weight(.semibold))
                if let v = app.version { Text(L("Versão \(v)", "Version \(v)")).foregroundStyle(.secondary) }
                if let d = details { Text(formatBytes(d.appBytes)).foregroundStyle(.secondary) }
            }
        }
        if !app.isRemovable, OptionalAppleContent.bundleIDs.contains(app.bundleID) {
            Text(L("Este app vem com o Mac, mas é opcional. Remova em Armazenamento › Apps opcionais da Apple.",
                   "This app comes with the Mac but is optional. Remove it under Storage › Optional Apple apps."))
                .foregroundStyle(.secondary)
            Button(L("Abrir Armazenamento", "Open Storage")) { model.selection = .storage }
        } else if !app.isRemovable {
            Text(L("Este app faz parte do macOS e não pode ser removido.", "This app is part of macOS and can't be removed."))
                .foregroundStyle(.secondary)
        } else if let d = details {
            let chosen = d.leftovers.filter { !excluded.contains($0.path) }
            let total = d.appBytes + chosen.reduce(0) { $0 + $1.bytes }
            Card(title: L("Também será removido", "Also removed"), symbol: "folder") {
                if d.leftovers.isEmpty {
                    Text(L("Nenhum arquivo deste app foi encontrado na sua pasta Biblioteca.",
                           "No files from this app were found in your Library folder."))
                        .foregroundStyle(.secondary)
                }
                ForEach(d.leftovers, id: \.path) { item in
                    Toggle(isOn: Binding(get: { !excluded.contains(item.path) },
                                         set: { if $0 { excluded.remove(item.path) } else { excluded.insert(item.path) } })) {
                        HStack {
                            Text(friendlyName(item.path)).help(item.path)
                            if item.byNameOnly {
                                Text(L("pelo nome", "by name")).font(.caption)
                                    .padding(.horizontal, 5).background(.quaternary, in: Capsule())
                                    .help(L("Pasta com o mesmo nome do app, sem o identificador. Confira antes de marcar.",
                                            "Folder with the app's name but not its identifier. Check before selecting."))
                            }
                            Spacer()
                            Text(formatBytes(item.bytes)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                }
                Text(L("Marcados: arquivos com o identificador exato do app (\(app.bundleID)). Os marcados \"pelo nome\" ficam de fora até você marcar. Documentos e projetos nunca são tocados.",
                       "Selected: files with the app's exact identifier (\(app.bundleID)). Items found \"by name\" stay out until you select them. Documents and projects are never touched."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                if let working { ProgressView().controlSize(.small); Text(working).foregroundStyle(.secondary) }
                Spacer()
                Button(role: .destructive) { confirming = true } label: {
                    Text(L("Desinstalar (\(formatBytes(total)))", "Uninstall (\(formatBytes(total)))")).frame(minWidth: 160)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .disabled(working != nil || model.isBusy)
            }
            .confirmationDialog(L("Desinstalar \(app.name)?", "Uninstall \(app.name)?"), isPresented: $confirming) {
                Button(L("Desinstalar", "Uninstall"), role: .destructive) {
                    Task { await uninstall(app, leftovers: chosen.map(\.path)) }
                }
            } message: {
                if AppRemovalSupport.needsOwnership(app.url.path) {
                    Text(L("O app\(isRunning(app) ? " será fechado e" : "") vai para a Lixeira pelo Finder, que pede a sua senha porque o app foi instalado pelo sistema. \(chosen.count) arquivo(s) do app vão para a quarentena do DebloatCore.",
                           "The app\(isRunning(app) ? " will quit and" : "") goes to the Trash through Finder, which asks for your password because the system installed it. \(chosen.count) of its file(s) go to DebloatCore's quarantine."))
                } else {
                Text(L("O app\(isRunning(app) ? " será fechado e" : "") vai para a quarentena do DebloatCore junto com \(chosen.count) arquivo(s). Dá para recuperar pelo Histórico. Para liberar o espaço de vez, use Limpar em Armazenamento.",
                       "The app\(isRunning(app) ? " will quit and" : "") goes to DebloatCore's quarantine with \(chosen.count) file(s). You can restore it from History. To free the space for good, use Clean in Storage."))
                }
            }
        } else {
            ProgressView(L("Procurando arquivos do app…", "Looking for the app's files…"))
        }
    }

    private func friendlyName(_ path: String) -> String {
        let lib = NSHomeDirectory() + "/Library/"
        let rel = path.hasPrefix(lib) ? String(path.dropFirst(lib.count)) : path
        let folder = rel.split(separator: "/").first.map(String.init) ?? rel
        switch folder {
        case "Caches": return L("Cache", "Cache")
        case "Logs": return L("Registros", "Logs")
        case "Preferences": return L("Preferências", "Preferences")
        case "Application Support": return L("Dados do app", "App data")
        case "Containers": return L("Dados do app (contêiner)", "App data (container)")
        case "Saved Application State": return L("Estado das janelas", "Window state")
        case "HTTPStorages", "WebKit": return L("Dados da web do app", "App web data")
        default: return rel
        }
    }

    private func isRunning(_ app: InstalledApp) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty
    }

    private func uninstall(_ app: InstalledApp, leftovers: [String]) async {
        message = nil
        showAppManagementHint = false
        defer { working = nil }
        if isRunning(app) {
            working = L("Fechando \(app.name)…", "Quitting \(app.name)…")
            guard await AppRemovalSupport.quit(bundleID: app.bundleID) else {
                model.lastError = L("\(app.name) não fechou. Salve o que estiver aberto nele, feche o app e tente de novo.",
                                    "\(app.name) didn't quit. Save your work in it, quit the app and try again.")
                return
            }
        }
        if AppRemovalSupport.needsOwnership(app.url.path) {
            // App da App Store ou instalado por pacote: pertence ao sistema. Vai para a Lixeira pelo
            // Finder, que pede a senha ao macOS. Os arquivos do app na sua conta seguem pela quarentena.
            working = L("Aguardando sua autorização…", "Waiting for your authorization…")
            let path = app.url.path
            let failure = await Task.detached(priority: .userInitiated) { () -> String? in
                do { try AppRemovalSupport.moveApplicationToTrashWithFinder(path); return nil } catch { return "\(error)" }
            }.value
            if let failure {
                model.lastError = failure
                return
            }
            if !leftovers.isEmpty {
                working = L("Removendo os arquivos do app…", "Removing the app's files…")
                let plan = await model.plan(leftovers.map { SystemOperation.quarantine(path: $0) },
                                            title: L("Arquivos de \(app.name)", "\(app.name) files"))
                let _: ExecutionReport? = await withCheckedContinuation { cont in
                    model.apply(plan, policy: .continueOnFailure) { cont.resume(returning: $0) }
                }
            }
            message = L("\(app.name) foi para a Lixeira. Para desfazer, abra a Lixeira e use \"Pôr de volta\".",
                        "\(app.name) was moved to the Trash. To undo, open the Trash and use \"Put Back\".")
            refresh += 1
            return
        }
        guard let identity = QuarantineStore.applicationIdentity(at: app.url) else {
            model.lastError = L("Não foi possível ler o app.", "Couldn't read the app.")
            return
        }
        working = L("Removendo…", "Removing…")
        let plan = await model.planUninstall(path: app.url.path, identity: identity, leftovers: leftovers,
                                             title: L("Desinstalar \(app.name)", "Uninstall \(app.name)"))
        if let blocked = plan.blocked.first(where: { if case .quarantineApplication = $0.operation { return true }; return false }) {
            model.lastError = blocked.explanation ?? L("O app não pode ser removido agora.", "The app can't be removed right now.")
            return
        }
        let report: ExecutionReport? = await withCheckedContinuation { cont in
            model.apply(plan, policy: .continueOnFailure) { cont.resume(returning: $0) }
        }
        if let report, report.transaction.entries.contains(where: {
            if case .quarantineApplication = $0.operation { return $0.status == .verified }; return false
        }) {
            message = L("\(app.name) foi desinstalado.", "\(app.name) was uninstalled.")
            refresh += 1
        } else if report != nil, FileManager.default.fileExists(atPath: app.url.path) {
            // Desde o macOS 13, mover um app assinado por outro desenvolvedor exige a permissão
            // "Gerenciamento de apps"; sem ela o macOS recusa e o app fica no lugar.
            showAppManagementHint = true
        }
    }
}
