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
    /// As 15 fontes usam até 30 pedidos por verificação, dentro do limite público do GitHub.
    static let automaticInterval: TimeInterval = 6 * 3600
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

    private var rateLimitEnd: Date? {
        guard let report else { return nil }
        return report.statuses.values.compactMap { status -> Date? in
            guard case .rateLimited(let until)? = status.problem else { return nil }
            return max(until?.addingTimeInterval(5) ?? report.checkedAt.addingTimeInterval(3600),
                       report.checkedAt.addingTimeInterval(60))
        }.max()
    }

    private var retryIDs: Set<String> {
        Set(report?.statuses.compactMap { id, status -> String? in
            switch status.problem {
            case .failed?, .rateLimited?: return id
            default: return nil
            }
        } ?? [])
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

    /// Lê o cache sem rede e atualiza enquanto a janela do app estiver aberta.
    func monitor(currentMacOS: String, automatically: Bool) async {
        if lastSeenMacOS == nil { acknowledgeMacOS(currentMacOS) }
        if report == nil {
            let saved = await Task.detached(priority: .utility) { SourceUpdates.readReport() }.value
            if report == nil { report = saved }
        }
        guard automatically else { return }
        do {
            try await Task.sleep(for: .seconds(3))
            var nextFullCheck = report?.checkedAt.addingTimeInterval(Self.automaticInterval) ?? .distantPast
            var needsReleaseCheck = true
            while !Task.isCancelled {
                if let reset = rateLimitEnd, reset > Date() {
                    try await Task.sleep(for: .seconds(reset.timeIntervalSinceNow))
                    continue
                }
                let fullCheckDue = nextFullCheck <= Date()
                let retryDue = retryAt.map { $0 <= Date() } == true
                if needsReleaseCheck || fullCheckDue || (retryDue && releaseCheck == .unavailable) {
                    await checkForRelease()
                    needsReleaseCheck = false
                }
                if fullCheckDue {
                    await check()
                    nextFullCheck = Date().addingTimeInterval(Self.automaticInterval)
                } else if retryDue {
                    await check(retryingFailedSources: true)
                }
                let next = min(nextFullCheck, retryAt ?? .distantFuture)
                try await Task.sleep(for: .seconds(min(15 * 60, max(5, next.timeIntervalSinceNow))))
            }
        } catch {
            // Closing the window or turning off automatic checks cancels this task.
        }
    }

    private var retryAt: Date? {
        guard let report, !retryIDs.isEmpty else { return nil }
        return rateLimitEnd ?? report.checkedAt.addingTimeInterval(15 * 60)
    }

    func check(retryingFailedSources: Bool = false) async {
        guard let catalog, !isChecking, !Task.isCancelled else { return }
        guard rateLimitEnd.map({ $0 > Date() }) != true else { return }
        let retry = retryingFailedSources ? retryIDs : []
        let sources = retryingFailedSources ? catalog.sources.filter { retry.contains($0.id) } : catalog.sources
        guard !sources.isEmpty else { return }
        isChecking = true
        defer { isChecking = false }
        let fresh = await UpstreamChecker.check(sources, acknowledged: [:])
        guard !Task.isCancelled else { return }
        let merged = report?.merging(fresh) ?? fresh
        report = merged
        await Task.detached(priority: .utility) { SourceUpdates.writeReport(merged) }.value
    }

    func checkForRelease() async {
        guard releaseCheck != .checking, !Task.isCancelled else { return }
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
        for item in pendingNews {
            if let newest = item.newestDate { acknowledged[item.source.id] = newest }
        }
        UserDefaults.standard.set(acknowledged.mapValues(\.timeIntervalSince1970), forKey: Self.acknowledgedKey)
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
