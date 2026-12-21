import Foundation
import MacVeyraCore

/// Consulta a API pública do GitHub (sem login) para saber o que mudou nos projetos de referência.
/// Só lê títulos, datas e notas de versão: nada é baixado para o disco além desse relatório,
/// e nenhum código de terceiros é executado.
public enum UpstreamChecker {
    /// Commits por projeto em uma consulta. Mais que isso vira "mais commits no GitHub".
    static let commitPageSize = 30
    static let releasePageSize = 10
    /// Poucos pedidos ao mesmo tempo, para não esbarrar no limite secundário do GitHub.
    static let maxConcurrent = 4

    public static func check(_ sources: [UpstreamSource], acknowledged: [String: Date],
                             now: Date = Date()) async -> UpstreamReport {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 60
        configuration.waitsForConnectivity = false
        configuration.httpAdditionalHeaders = [
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "\(AppIdentity.name)/\(AppIdentity.version)",
        ]
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        var statuses: [String: UpstreamStatus] = [:]
        await withTaskGroup(of: (String, UpstreamStatus).self) { group in
            var remaining = sources[...]
            var rateLimit: UpstreamProblem?
            for _ in 0..<maxConcurrent {
                guard let source = remaining.popFirst() else { break }
                group.addTask { await entry(for: source, acknowledged: acknowledged, session: session) }
            }
            while let result = await group.next() {
                statuses[result.0] = result.1
                if case .rateLimited? = result.1.problem { rateLimit = result.1.problem }
                if rateLimit == nil, !Task.isCancelled, let source = remaining.popFirst() {
                    group.addTask { await entry(for: source, acknowledged: acknowledged, session: session) }
                }
            }
            if let rateLimit {
                for source in remaining { statuses[source.id] = UpstreamStatus(problem: rateLimit) }
            }
        }
        return UpstreamReport(checkedAt: now, statuses: statuses)
    }

    // MARK: Um projeto

    private static func entry(for source: UpstreamSource, acknowledged: [String: Date],
                              session: URLSession) async -> (String, UpstreamStatus) {
        let since = max(source.reviewedAt, acknowledged[source.id] ?? .distantPast)
        return (source.id, await status(of: source, since: since, session: session))
    }

    private static func status(of source: UpstreamSource, since: Date, session: URLSession) async -> UpstreamStatus {
        guard let repository = source.repository else { return UpstreamStatus(problem: .notConfigured) }
        var status = UpstreamStatus()
        if source.track != .commits {
            do {
                status.releases = try await releases(repository, session: session).filter { $0.date > since }
            } catch {
                status.problem = error as? UpstreamProblem ?? .failed
            }
        }
        let wantsCommits = source.track == .commits || source.track == .both
            || (source.track == .auto && status.releases.isEmpty)
        if wantsCommits {
            if case .notFound? = status.problem { return status }
            if case .rateLimited? = status.problem { return status }
            do {
                (status.commits, status.hasMoreCommits) = try await commits(repository, since: since, session: session)
            } catch {
                status.problem = error as? UpstreamProblem ?? .failed
            }
        }
        return status
    }

    private struct ReleaseDTO: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: URL
        let published_at: Date?
        let draft: Bool
        let prerelease: Bool
    }

    private struct CommitDTO: Decodable {
        struct Details: Decodable {
            struct Person: Decodable { let date: Date? }
            let message: String
            let author: Person?
            let committer: Person?
        }
        let sha: String
        let html_url: URL
        let commit: Details
    }

    private static func releases(_ repository: String, session: URLSession) async throws -> [UpstreamRelease] {
        let data = try await get("/repos/\(repository)/releases?per_page=\(releasePageSize)", session: session)
        return try decoder().decode([ReleaseDTO].self, from: data).compactMap { dto in
            guard !dto.draft, let date = dto.published_at else { return nil }
            let title = dto.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return UpstreamRelease(tag: dto.tag_name, title: title.isEmpty ? dto.tag_name : title,
                                   notes: String((dto.body ?? "").prefix(4_000)), url: dto.html_url,
                                   date: date, isPrerelease: dto.prerelease)
        }
    }

    private static func commits(_ repository: String, since: Date,
                                session: URLSession) async throws -> ([UpstreamCommit], Bool) {
        let stamp = since.formatted(.iso8601)
        let query = "per_page=\(commitPageSize)&since=" + (stamp.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? stamp)
        let data = try await get("/repos/\(repository)/commits?" + query, session: session)
        let list = try decoder().decode([CommitDTO].self, from: data)
        let commits = list.compactMap { dto -> UpstreamCommit? in
            guard let date = dto.commit.committer?.date ?? dto.commit.author?.date else { return nil }
            let firstLine = dto.commit.message.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? ""
            return UpstreamCommit(sha: dto.sha, message: String(firstLine.prefix(200)), url: dto.html_url, date: date)
        }
        return (commits, list.count >= commitPageSize)
    }

    // MARK: Rede

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static func get(_ path: String, session: URLSession) async throws -> Data {
        guard let url = URL(string: "https://api.github.com" + path) else { throw UpstreamProblem.failed }
        let result: (Data, URLResponse)
        do {
            result = try await session.data(from: url)
        } catch {
            throw UpstreamProblem.failed
        }
        let (data, response) = result
        guard let http = response as? HTTPURLResponse else { throw UpstreamProblem.failed }
        switch http.statusCode {
        case 200: return data
        case 409: return Data("[]".utf8) // repositório vazio
        case 404, 451: throw UpstreamProblem.notFound
        case 403, 429:
            let reset = http.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap { TimeInterval($0) }
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap { TimeInterval($0) }
            if http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" || http.statusCode == 429 || retryAfter != nil {
                let until = retryAfter.map { Date().addingTimeInterval($0) } ?? reset.map(Date.init(timeIntervalSince1970:))
                throw UpstreamProblem.rateLimited(until: until)
            }
            throw UpstreamProblem.failed
        default:
            throw UpstreamProblem.failed
        }
    }
}
