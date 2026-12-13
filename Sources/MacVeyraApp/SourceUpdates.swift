import Foundation
import MacVeyraCore
import MacVeyraSystem
import Observation

/// Novidades dos projetos de referência e aviso de macOS novo.
/// Só leitura: o app mostra o que mudou e quem fez; atualizar os motores continua sendo uma
/// nova versão do DebloatCore, revisada à mão e respeitando a licença de cada projeto.
@MainActor
@Observable
final class SourceUpdates {
    enum ReleaseCheck: Equatable {
        case idle, checking, noRelease, current, newer(AppReleaseVersion), installedIsNewer
        case unknownVersion(String), unavailable
    }

    private struct Release: Decodable { let tag_name: String }

    let catalog: UpstreamCatalog?
    private(set) var report: UpstreamReport?
    private(set) var isChecking = false
    private(set) var releaseCheck: ReleaseCheck = .idle
    private(set) var acknowledged: [String: Date]
    /// macOS da última vez que o aviso foi dispensado, como "27.3 (26C5056a)".
    private(set) var lastSeenMacOS: String?
    @ObservationIgnored private var started = false

    /// Uma verificação automática a cada ~20 h no máximo: 15 projetos cabem com folga
    /// no limite de 60 consultas por hora do GitHub sem login.
    static let automaticInterval: TimeInterval = 20 * 3600
    private static let acknowledgedKey = "upstreamAcknowledged"
    private static let lastSeenMacOSKey = "lastSeenMacOS"

    init() {
        catalog = try? UpstreamCatalog.loadBundled()
        let stored = UserDefaults.standard.dictionary(forKey: Self.acknowledgedKey) as? [String: Double] ?? [:]
        acknowledged = stored.mapValues(Date.init(timeIntervalSince1970:))
        lastSeenMacOS = UserDefaults.standard.string(forKey: Self.lastSeenMacOSKey)
    }

    // MARK: Estado

    var changesSinceReview: [UpstreamNews] { news(ignoringSeen: true) }
    var pendingNews: [UpstreamNews] { news(ignoringSeen: false) }

    var uncheckedSourceCount: Int {
        catalog?.sources.filter { source in
            guard let status = report?.statuses[source.id] else { return true }
            return status.problem != nil
        }.count ?? 0
    }

    private func news(ignoringSeen: Bool) -> [UpstreamNews] {
        guard let catalog else { return [] }
        return catalog.sources.map {
            UpstreamNews.pending(for: $0, status: report?.statuses[$0.id],
                                 acknowledgedAt: ignoringSeen ? nil : acknowledged[$0.id])
        }.filter { !$0.isEmpty }
    }

    /// Número mostrado ao lado de "Atualizações" na barra lateral.
    func badgeCount(macOS: String) -> Int {
        let availableRelease: Int
        if case .newer = releaseCheck {
            availableRelease = 1
        } else {
            availableRelease = 0
        }
        return pendingNews.count + availableRelease + (macOSChanged(current: macOS) ? 1 : 0)
    }

    /// O macOS mudou desde a última vez que o aviso foi visto. Na primeira abertura só registra.
    func macOSChanged(current: String) -> Bool {
        lastSeenMacOS != nil && lastSeenMacOS != current
    }

    // MARK: Ações

    /// Lê o último relatório salvo e, se a opção estiver ligada, verifica uma vez por dia.
    func start(currentMacOS: String) {
        guard !started else { return }
        started = true
        if lastSeenMacOS == nil { acknowledgeMacOS(currentMacOS) }
        Task { [weak self] in
            let saved = await Task.detached(priority: .utility) { SourceUpdates.readReport() }.value
            guard let self else { return }
            if self.report == nil { self.report = saved }
            guard UserDefaults.standard.bool(forKey: Preferences.autoCheckSources) else { return }
            // Espera a abertura do app terminar antes de ir à rede.
            try? await Task.sleep(for: .seconds(20))
            guard UserDefaults.standard.bool(forKey: Preferences.autoCheckSources) else { return }
            if self.releaseCheck == .idle { await self.checkForRelease() }
            if self.report.map({ Date().timeIntervalSince($0.checkedAt) >= Self.automaticInterval }) ?? true {
                await self.check()
            }
        }
    }

    func check() async {
        guard let catalog, !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        let fresh = await UpstreamChecker.check(catalog.sources, acknowledged: [:])
        let merged = report?.merging(fresh) ?? fresh
        report = merged
        Task.detached(priority: .utility) { SourceUpdates.writeReport(merged) }
    }

    func checkForRelease() async {
        guard releaseCheck != .checking else { return }
        releaseCheck = .checking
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
                releaseCheck = .noRelease
            case 200:
                let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
                guard let latest = AppReleaseVersion(tag: tag),
                      let installed = AppReleaseVersion(tag: AppIdentity.releaseTag) else {
                    releaseCheck = .unknownVersion(tag)
                    return
                }
                switch latest.status(comparedTo: installed) {
                case .updateAvailable: releaseCheck = .newer(latest)
                case .current: releaseCheck = .current
                case .installedIsNewer: releaseCheck = .installedIsNewer
                case .buildUnknown: releaseCheck = .unknownVersion(tag)
                }
            default:
                releaseCheck = .unavailable
            }
        } catch { releaseCheck = Task.isCancelled ? .idle : .unavailable }
    }

    func markSeen(_ item: UpstreamNews) {
        guard let newest = item.newestDate else { return }
        acknowledged[item.source.id] = max(newest, acknowledged[item.source.id] ?? .distantPast)
        UserDefaults.standard.set(acknowledged.mapValues(\.timeIntervalSince1970), forKey: Self.acknowledgedKey)
    }

    func markAllSeen() {
        for item in pendingNews { markSeen(item) }
    }

    func acknowledgeMacOS(_ current: String) {
        lastSeenMacOS = current
        UserDefaults.standard.set(current, forKey: Self.lastSeenMacOSKey)
    }

    // MARK: Disco

    private nonisolated static var reportURL: URL {
        AppIdentity.supportDirectory().appendingPathComponent("upstream-review-report.json")
    }

    private nonisolated static func readReport() -> UpstreamReport? {
        guard let data = try? Data(contentsOf: reportURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(UpstreamReport.self, from: data)
    }

    private nonisolated static func writeReport(_ report: UpstreamReport) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(report) else { return }
        try? FileManager.default.createDirectory(at: reportURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: reportURL, options: .atomic)
    }
}
