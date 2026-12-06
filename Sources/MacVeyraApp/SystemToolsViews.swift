import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct LabView: View {
    @EnvironmentObject private var model: AppModel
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
                    LabeledContent(AppIdentity.name, value: "\(AppIdentity.version) (build \(AppIdentity.build))")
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
                let version = tag.first == "v" ? String(tag.dropFirst()) : tag
                guard let latest = MacOSVersion(string: version), let installed = MacOSVersion(string: AppIdentity.version) else {
                    check = .unknownVersion(tag)
                    return
                }
                check = latest > installed ? .newer(tag) : .current(tag)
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
    let identity: ApplicationIdentity?
    var id: URL { url }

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
                                identity: QuarantineStore.applicationIdentity(at: url))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var associatedPaths: [URL] {
        guard OperationValidator.isValidPreferenceDomain(bundleID),
              !bundleID.hasPrefix("."), bundleID != "NSGlobalDomain" else { return [] }
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ["Caches/\(bundleID)", "Logs/\(bundleID)", "Preferences/\(bundleID).plist", "Application Support/\(bundleID)"]
            .map { home.appendingPathComponent("Library/\($0)") }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }
}

struct UninstallerView: View {
    @EnvironmentObject private var model: AppModel
    @ViewState private var apps: [InstalledApp] = []
    @ViewState private var selectedID: URL?
    @ViewState private var search = ""
    @ViewState private var loading = true
    @ViewState private var refresh = 0
    @ViewState private var planBox: PlanBox?
    @ViewState private var planning = false

    private var filtered: [InstalledApp] {
        apps.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
            || $0.bundleID.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        HSplitView {
            List(filtered, selection: $selectedID) { app in
                Text(app.name).tag(app.id)
            }
            .frame(minWidth: 215, idealWidth: 240)
            .overlay {
                if loading { ProgressView() }
                else if filtered.isEmpty {
                    ContentUnavailableView(L("Nenhum app encontrado", "No apps found"), systemImage: "app.dashed")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L("Mova um app elegível para a quarentena. Você pode recuperá-lo pelo Histórico.",
                           "Move an eligible app to quarantine. You can restore it from History."))
                        .foregroundStyle(.secondary)
                    Button(L("Atualizar inventário", "Refresh inventory")) { refresh += 1 }.disabled(loading)
                    if let app = filtered.first(where: { $0.id == selectedID }) {
                        Card(title: app.name, symbol: "app") {
                            Text(app.bundleID).font(.caption.monospaced()).textSelection(.enabled)
                            Text(app.url.path).textSelection(.enabled)
                            Button(L("Revisar desinstalação", "Review uninstall")) {
                                guard let identity = app.identity else { return }
                                planning = true
                                Task {
                                    let title = L("Desinstalar \(app.name)", "Uninstall \(app.name)")
                                    planBox = PlanBox(plan: await model.planUninstall(path: app.url.path, identity: identity, title: title))
                                    planning = false
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(app.identity == nil || model.isBusy || planning)
                        }
                        Card(title: L("Arquivos para revisar", "Files to review"), symbol: "folder") {
                            let paths = app.associatedPaths
                            if paths.isEmpty {
                                Text(L("Nenhum arquivo com o identificador exato nas pastas consultadas.",
                                       "No files with an exact bundle identifier match in the scanned folders."))
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(paths, id: \.self) { url in
                                Text(url.path).font(.caption.monospaced()).textSelection(.enabled)
                            }
                            Text(L("Preferências, arquivos associados e dados do app permanecem no lugar.",
                                   "Preferences, associated files and app data stay in place."))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(20)
            }
            .frame(minWidth: 300)
        }
        .searchable(text: $search, prompt: L("Buscar app", "Search apps"))
        .sheet(item: $planBox) { box in
            PlanPreview(plan: box.plan, applyTitle: L("Mover para quarentena", "Move to quarantine")) {
                model.apply(box.plan)
            }
        }
        .onChange(of: model.isBusy) { old, busy in
            if old && !busy { refresh += 1 }
        }
        .task(id: refresh) {
            loading = true
            let result = await Task.detached(priority: .utility) { InstalledApp.inventory() }.value
            guard !Task.isCancelled else { return }
            apps = result
            if !result.contains(where: { $0.id == selectedID }) { selectedID = result.first?.id }
            loading = false
        }
    }
}
