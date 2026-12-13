import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Estado observado antes de uma operação, usado para restaurar exatamente o
/// que existia (seção 29): "inexistente", "falso" e "personalizado" são distintos.
public enum PriorState: Codable, Hashable, Sendable {
    /// `nil` quando o estado do serviço não pôde ser lido.
    case service(disabled: Bool?)
    case preference(PreferenceValue)
    case file(existed: Bool)
    case extensionElection(ExtensionElection)
    case none
}

public enum EntryStatus: String, Codable, Sendable {
    /// Registrado antes da execução. Se o app cair aqui, a operação pode ou não ter ocorrido.
    case pending
    case applied
    case verified
    case skipped
    case failed
    case restored
}

public struct JournalEntry: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var operation: SystemOperation
    public var prior: PriorState
    public var status: EntryStatus
    public var message: String?
    /// Id da quarentena quando a operação moveu um arquivo.
    public var quarantineEntryID: String?
    /// `nil` em diários antigos, nos quais a entrada pode ter sido executada.
    public var attempted: Bool?
    public var date: Date

    public init(id: UUID = UUID(), operation: SystemOperation, prior: PriorState, status: EntryStatus = .pending,
                message: String? = nil, quarantineEntryID: String? = nil, date: Date = Date()) {
        self.id = id
        self.operation = operation
        self.prior = prior
        self.status = status
        self.message = message
        self.quarantineEntryID = quarantineEntryID
        self.date = date
    }

    /// Operação que devolve o estado anterior, ou `nil` se não há o que desfazer
    /// ou se a restauração não é possível.
    public var inverse: SystemOperation? {
        switch (operation, prior) {
        case (.disableService(let l, let d), .service(let disabled)):
            return disabled == false ? .enableService(label: l, domain: d) : nil
        case (.enableService(let l, let d), .service(let disabled)):
            return disabled == true ? .disableService(label: l, domain: d) : nil
        case (.setPreference(let t, _), .preference(let old)):
            return .setPreference(t, old)
        case (.setExtension(let id, _), .extensionElection(let old)):
            return .setExtension(id: id, election: old)
        case (.quarantine(let path), .file(existed: true)),
             (.quarantineApplication(let path, _), .file(existed: true)):
            guard let q = quarantineEntryID else { return nil }
            return .restoreFromQuarantine(entryID: q, originalPath: path)
        default:
            return nil
        }
    }
}

public enum TransactionKind: String, Codable, Sendable {
    case apply
    case restore
}

public enum TransactionState: String, Codable, Sendable {
    /// Em andamento (ou interrompida, se encontrada assim ao abrir o app).
    case open
    case committed
    case failed
    case rolledBack
    case recoveryNeeded
}

/// Datas ISO 8601 do diário, com milissegundos.
enum JournalDate {
    static func string(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    static func date(from text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}

public struct ChangeTransaction: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var kind: TransactionKind
    public var title: String
    public var profileID: String?
    public var createdAt: Date
    public var finishedAt: Date?
    public var state: TransactionState
    public var entries: [JournalEntry]
    /// Para transações de restauração: a transação de origem.
    public var restoresTransactionID: UUID?
    var restoringEntries: Set<UUID>?
    public var macOSVersion: String

    public init(id: UUID = UUID(), kind: TransactionKind, title: String, profileID: String? = nil,
                createdAt: Date = Date(), restoresTransactionID: UUID? = nil,
                macOSVersion: String = MacOSVersion.current.description) {
        self.id = id
        self.kind = kind
        self.title = title
        self.profileID = profileID
        self.createdAt = createdAt
        self.state = .open
        self.entries = []
        self.restoresTransactionID = restoresTransactionID
        self.macOSVersion = macOSVersion
    }

    /// Ordem cronológica estável. Diários gravados antes desta versão guardam só segundos:
    /// no empate, a restauração conta como posterior à aplicação.
    public func happened(before other: ChangeTransaction) -> Bool {
        if createdAt != other.createdAt { return createdAt < other.createdAt }
        let rank = kind == .apply ? 0 : 1, otherRank = other.kind == .apply ? 0 : 1
        if rank != otherRank { return rank < otherRank }
        return id.uuidString < other.id.uuidString
    }

    /// Entradas cuja restauração faz sentido, na ordem inversa da aplicação.
    public var restorableEntries: [JournalEntry] {
        entries.filter {
            $0.attempted != false && [.applied, .verified, .pending, .failed].contains($0.status) && $0.inverse != nil
        }.reversed()
    }
}

/// Diário de transações com gravação antecipada (write-ahead): cada passo é
/// salvo em disco antes de executar, para recuperar após interrupções.
public final class TransactionJournal: @unchecked Sendable {
    public let directory: URL
    private let lock = NSLock()
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directory: URL, fileManager: FileManager = .default) throws {
        self.directory = directory
        self.fileManager = fileManager
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        // Milissegundos: duas transações no mesmo segundo (aplicar e logo restaurar) mantêm a ordem.
        // A leitura aceita também o formato antigo, só com segundos.
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(JournalDate.string(from: date))
        }
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = JournalDate.date(from: text) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "data inválida: \(text)")
            }
            return date
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true,
                                        attributes: [.posixPermissions: 0o700])
    }

    public static func defaultJournal() throws -> TransactionJournal {
        try TransactionJournal(directory: AppIdentity.supportDirectory().appendingPathComponent("Journal", isDirectory: true))
    }

    private func url(for id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).json") }

    /// Serializa execução, restauração e recuperação entre o app e o CLI.
    func withExclusiveOperation<T>(_ body: () throws -> T) throws -> T {
        let path = directory.appendingPathComponent("operation.lock").path
        let fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw BackendError.commandFailed("não foi possível abrir o bloqueio do diário") }
        defer { _ = close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            throw BackendError.commandFailed("outra operação está usando o diário")
        }
        return try body()
    }

    public func save(_ t: ChangeTransaction) throws {
        lock.lock(); defer { lock.unlock() }
        let data = try encoder.encode(t)
        try data.write(to: url(for: t.id), options: [.atomic])
    }

    public func load(_ id: UUID) throws -> ChangeTransaction {
        lock.lock(); defer { lock.unlock() }
        let transaction = try decoder.decode(ChangeTransaction.self, from: Data(contentsOf: url(for: id)))
        guard transaction.id == id else { throw BackendError.commandFailed("identificador divergente no diário") }
        return transaction
    }

    /// Todas as transações, mais recentes primeiro. Arquivos corrompidos são ignorados
    /// e listados em `unreadable` para o relatório.
    public func all() -> (transactions: [ChangeTransaction], unreadable: [URL]) {
        lock.lock(); defer { lock.unlock() }
        let files = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var out: [ChangeTransaction] = []
        var bad: [URL] = []
        for f in files where f.pathExtension == "json" {
            if let id = UUID(uuidString: f.deletingPathExtension().lastPathComponent),
               let data = try? Data(contentsOf: f), let t = try? decoder.decode(ChangeTransaction.self, from: data), t.id == id {
                out.append(t)
            } else {
                bad.append(f)
            }
        }
        return (out.sorted { $1.happened(before: $0) }, bad)
    }

    /// Transações que ficaram abertas: o app foi encerrado no meio da aplicação.
    public func incompleteTransactions() -> [ChangeTransaction] {
        all().transactions.filter { $0.state == .open || $0.state == .recoveryNeeded }
    }

    /// Exporta o histórico como JSON legível.
    public func exportReport() throws -> Data {
        let transactions = all().transactions
        lock.lock(); defer { lock.unlock() }
        return try encoder.encode(transactions)
    }
}
