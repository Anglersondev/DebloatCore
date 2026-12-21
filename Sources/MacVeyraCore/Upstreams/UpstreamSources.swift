import Foundation

/// Projeto de referência que cedeu código ou ideias ao DebloatCore.
/// Só dados: o app lê as novidades públicas dele, mas nunca baixa nem executa o código.
public struct UpstreamSource: Codable, Identifiable, Hashable, Sendable {
    /// Como o projeto entrou no DebloatCore. A licença decide qual relação é permitida.
    public enum Relation: String, Codable, Sendable {
        /// Licença MIT: código ou dados adaptados, com o aviso em THIRD_PARTY_NOTICES.md.
        case adapted
        /// Só a ideia, reimplementada do zero.
        case inspired
        /// Só consultado.
        case reference
    }

    /// O que acompanhar no GitHub.
    public enum Track: String, Codable, Sendable {
        case releases, commits, both
        /// Releases desde a revisão ou, se não houver, os commits.
        case auto
    }

    public var id: String
    public var name: String
    public var author: String
    /// "dono/nome" no GitHub. `nil` enquanto o endereço não foi confirmado.
    public var repository: String?
    /// Vazio quando o projeto não declara licença.
    public var license: String
    public var relation: Relation
    public var track: Track
    /// Data até onde as mudanças do projeto já foram revistas no DebloatCore.
    public var reviewedAt: Date
    public var usedFor: LocalizedText

    public var url: URL? { repository.flatMap { URL(string: "https://github.com/" + $0) } }
    public var releasesURL: URL? { url?.appendingPathComponent("releases") }
    public var commitsURL: URL? { url?.appendingPathComponent("commits") }

    /// Aceita só "dono/nome" com os caracteres que o GitHub permite, para o endereço
    /// montado a partir dele nunca apontar para outro lugar.
    static func isValidRepository(_ value: String) -> Bool {
        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        return parts.count == 2 && parts.allSatisfy { part in
            !part.isEmpty && part.count <= 100 && part != "." && part != ".."
                && part.unicodeScalars.allSatisfy { $0.isASCII && allowed.contains($0) }
        }
    }
}

public struct UpstreamCatalog: Sendable {
    public static let supportedSchemaVersion = 1
    public var sources: [UpstreamSource]
    /// Última versão do macOS em que as funções do DebloatCore foram revistas.
    public var testedMacOS: MacOSVersion

    public func source(id: String) -> UpstreamSource? { sources.first { $0.id == id } }

    public static func loadBundled() throws -> UpstreamCatalog {
        guard let url = try Catalog.resourceBundle().url(forResource: "upstreams", withExtension: "json") else {
            throw CatalogError.missingResource("upstreams.json")
        }
        return try decode(Data(contentsOf: url))
    }

    public static func decode(_ data: Data) throws -> UpstreamCatalog {
        struct Document: Decodable {
            var schemaVersion: Int
            var testedMacOS: MacOSVersion
            var sources: [UpstreamSource]
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let document = try decoder.decode(Document.self, from: data)
        guard document.schemaVersion == supportedSchemaVersion else {
            throw CatalogError.unsupportedSchema("upstreams", document.schemaVersion)
        }
        guard Set(document.sources.map(\.id)).count == document.sources.count else {
            throw CatalogError.invalidEntry("upstreams: id repetido")
        }
        for source in document.sources {
            if let repository = source.repository, !UpstreamSource.isValidRepository(repository) {
                throw CatalogError.invalidEntry("upstreams: repositório inválido em \(source.id)")
            }
        }
        return UpstreamCatalog(sources: document.sources, testedMacOS: document.testedMacOS)
    }
}

// MARK: Novidades

public struct UpstreamRelease: Codable, Hashable, Sendable {
    public var tag: String
    public var title: String
    public var notes: String
    public var url: URL
    public var date: Date
    public var isPrerelease: Bool

    public init(tag: String, title: String, notes: String, url: URL, date: Date, isPrerelease: Bool) {
        self.tag = tag
        self.title = title
        self.notes = notes
        self.url = url
        self.date = date
        self.isPrerelease = isPrerelease
    }
}

public struct UpstreamCommit: Codable, Hashable, Sendable {
    public var sha: String
    /// Primeira linha da mensagem.
    public var message: String
    public var url: URL
    public var date: Date

    public init(sha: String, message: String, url: URL, date: Date) {
        self.sha = sha
        self.message = message
        self.url = url
        self.date = date
    }
}

public enum UpstreamProblem: Error, Codable, Hashable, Sendable {
    /// Sem endereço confirmado no catálogo.
    case notConfigured
    /// O repositório sumiu, mudou de nome ou ficou privado.
    case notFound
    /// O GitHub limita 60 consultas por hora sem login.
    case rateLimited(until: Date?)
    case failed
}

/// Resultado da última consulta de um projeto.
public struct UpstreamStatus: Codable, Hashable, Sendable {
    public var releases: [UpstreamRelease]
    public var commits: [UpstreamCommit]
    /// A lista de commits veio cortada no limite da página.
    public var hasMoreCommits: Bool
    public var problem: UpstreamProblem?

    public init(releases: [UpstreamRelease] = [], commits: [UpstreamCommit] = [],
                hasMoreCommits: Bool = false, problem: UpstreamProblem? = nil) {
        self.releases = releases
        self.commits = commits
        self.hasMoreCommits = hasMoreCommits
        self.problem = problem
    }
}

/// Última verificação completa, guardada em disco para o app mostrar sem rede.
public struct UpstreamReport: Codable, Hashable, Sendable {
    public var checkedAt: Date
    public var statuses: [String: UpstreamStatus]

    public init(checkedAt: Date, statuses: [String: UpstreamStatus]) {
        self.checkedAt = checkedAt
        self.statuses = statuses
    }

    /// Junta uma nova verificação a esta. Um projeto que falhou agora mantém o que já
    /// se sabia dele, para uma queda de rede não apagar novidades já encontradas.
    public func merging(_ newer: UpstreamReport) -> UpstreamReport {
        var merged = statuses
        for (id, status) in newer.statuses {
            if let problem = status.problem, problem != .notFound, problem != .notConfigured, var old = merged[id] {
                var tags = Set(status.releases.map(\.tag))
                var shas = Set(status.commits.map(\.sha))
                old.releases = status.releases + old.releases.filter { tags.insert($0.tag).inserted }
                old.commits = status.commits + old.commits.filter { shas.insert($0.sha).inserted }
                old.hasMoreCommits = status.hasMoreCommits || old.hasMoreCommits
                old.problem = problem
                merged[id] = old
            } else {
                merged[id] = status
            }
        }
        return UpstreamReport(checkedAt: newer.checkedAt, statuses: merged)
    }
}

/// O que ainda não foi visto de um projeto.
public struct UpstreamNews: Hashable, Sendable {
    public var source: UpstreamSource
    public var releases: [UpstreamRelease]
    public var commits: [UpstreamCommit]
    public var hasMoreCommits: Bool

    public var isEmpty: Bool { releases.isEmpty && commits.isEmpty }
    /// Data do item mais novo, usada para marcar como visto sem perder o que vier depois.
    public var newestDate: Date? { (releases.map(\.date) + commits.map(\.date)).max() }

    /// Filtra o relatório pelo que veio depois da revisão do catálogo e do último "marcar como visto".
    public static func pending(for source: UpstreamSource, status: UpstreamStatus?,
                               acknowledgedAt: Date?) -> UpstreamNews {
        let baseline = max(source.reviewedAt, acknowledgedAt ?? .distantPast)
        let releases = (status?.releases ?? []).filter { $0.date > baseline }.sorted { $0.date > $1.date }
        let commits = (status?.commits ?? []).filter { $0.date > baseline }.sorted { $0.date > $1.date }
        return UpstreamNews(source: source, releases: releases, commits: commits,
                            hasMoreCommits: !commits.isEmpty && status?.hasMoreCommits == true)
    }
}

/// Texto pronto para colar numa conversa e pedir a atualização dos motores do app.
public enum UpstreamSummary {
    public static func markdown(news: [UpstreamNews], macOS: (current: String, tested: MacOSVersion)?,
                                appVersion: String, maxCommits: Int = 8) -> String {
        var lines = ["# Novidades das fontes do DebloatCore \(appVersion)", ""]
        if let macOS {
            lines.append("- macOS deste Mac: \(macOS.current). Última versão revista no DebloatCore: \(macOS.tested).")
            lines.append("")
        }
        let day = ISO8601DateFormatter()
        day.formatOptions = [.withFullDate]
        let pending = news.filter { !$0.isEmpty }
        if pending.isEmpty {
            lines.append("Nenhuma novidade pendente nos projetos de referência.")
        } else {
            lines.append("Revise as mudanças abaixo e registre o que entra na próxima build. Atualize reviewedAt só nos projetos que você realmente revisou, até a data da última mudança conferida.")
            lines.append("")
        }
        for item in pending {
            let source = item.source
            let license = source.license.isEmpty ? "sem licença declarada" : source.license
            lines.append("## \(source.name) (\(license))")
            if let url = source.url { lines.append(url.absoluteString) }
            lines.append("Usado no DebloatCore: \(source.usedFor.ptBR)")
            lines.append("- Revisado até \(source.reviewedAt.ISO8601Format()).")
            if let newest = item.newestDate {
                lines.append("- Mudança mais recente nesta consulta: \(newest.ISO8601Format()).")
            }
            for release in item.releases {
                lines.append("- Release \(release.tag) (\(day.string(from: release.date))): \(release.url.absoluteString)")
            }
            for commit in item.commits.prefix(maxCommits) {
                lines.append("- Commit \(commit.sha.prefix(7)): \(commit.message) (\(commit.url.absoluteString))")
            }
            let hidden = item.commits.count - min(item.commits.count, maxCommits)
            if hidden > 0 || item.hasMoreCommits {
                lines.append("- Mais commits: \(source.commitsURL?.absoluteString ?? "")")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
