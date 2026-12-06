import Foundation

public enum FailurePolicy: Sendable {
    /// Para na primeira falha e desfaz o que já foi aplicado nesta transação.
    case stopAndRollback
    /// Continua; as falhas ficam registradas.
    case continueOnFailure
}

public struct ExecutionReport: Sendable {
    public var transaction: ChangeTransaction
    public var verified: Int { transaction.entries.filter { $0.status == .verified }.count }
    public var failed: [JournalEntry] { transaction.entries.filter { $0.status == .failed } }
    public var rolledBack: Bool { transaction.state == .rolledBack }
}

/// Aplica planos com diário, verificação posterior e restauração
/// (Autorizar → Aplicar → Verificar → Restaurar, seções 24 e 29).
public final class OperationExecutor: @unchecked Sendable {
    public let backend: SystemBackend
    public let journal: TransactionJournal
    public let validator: OperationValidator

    public init(backend: SystemBackend, journal: TransactionJournal, validator: OperationValidator) {
        self.backend = backend
        self.journal = journal
        self.validator = validator
    }

    /// Executa somente os passos `.change` do plano. O chamador é responsável por
    /// ter mostrado a prévia e obtido a autorização do usuário.
    @discardableResult
    public func apply(_ plan: OperationPlan, policy: FailurePolicy = .stopAndRollback,
                      isCancelled: () -> Bool = { false }) throws -> ExecutionReport {
        var tx = ChangeTransaction(kind: .apply, title: plan.title, profileID: plan.profileID)
        for step in plan.skipped {
            tx.entries.append(JournalEntry(operation: step.operation, prior: step.prior, status: .skipped,
                                           message: "já estava aplicado"))
        }
        try journal.save(tx)
        for step in plan.executable {
            if isCancelled() {
                tx.state = .failed
                try finish(&tx, message: nil)
                try rollback(&tx)
                return ExecutionReport(transaction: tx)
            }
            let ok = try run(step.operation, prior: step.prior, in: &tx)
            if !ok && policy == .stopAndRollback {
                try rollback(&tx)
                return ExecutionReport(transaction: tx)
            }
        }
        tx.state = tx.entries.contains { $0.status == .failed } ? .failed : .committed
        try finish(&tx, message: nil)
        return ExecutionReport(transaction: tx)
    }

    /// Executa uma operação registrando antes (pending) e depois (verified/failed).
    private func run(_ op: SystemOperation, prior: PriorState, in tx: inout ChangeTransaction) throws -> Bool {
        var entry = JournalEntry(operation: op, prior: prior)
        tx.entries.append(entry)
        let index = tx.entries.count - 1
        try journal.save(tx)
        do {
            try validator.validate(op)
            let result = try backend.perform(op)
            entry.quarantineEntryID = result.quarantineEntryID
            entry.status = .applied
            tx.entries[index] = entry
            try journal.save(tx)
            if try verify(op) {
                entry.status = .verified
            } else {
                entry.status = .failed
                entry.message = "a verificação posterior não confirmou a mudança (o macOS pode ter revertido)"
            }
        } catch {
            entry.status = .failed
            entry.message = String(describing: error)
        }
        tx.entries[index] = entry
        try journal.save(tx)
        return entry.status == .verified
    }

    /// Confirma, relendo o sistema, que a operação produziu o estado desejado.
    func verify(_ op: SystemOperation) throws -> Bool {
        switch op {
        case .disableService(let l, let d):
            return try backend.isServiceDisabled(label: l, domain: d) == true
        case .enableService(let l, let d):
            return try backend.isServiceDisabled(label: l, domain: d) == false
        case .setPreference(let t, let v):
            return try backend.readPreference(t) == v
        case .quarantine(let path):
            return !backend.fileExists(atPath: path)
        case .restoreFromQuarantine(_, let path):
            return backend.fileExists(atPath: path)
        }
    }

    private func rollback(_ tx: inout ChangeTransaction) throws {
        for entry in tx.restorableEntries {
            guard let inverse = entry.inverse,
                  let i = tx.entries.firstIndex(where: { $0.id == entry.id }) else { continue }
            do {
                try validator.validate(inverse)
                _ = try backend.perform(inverse)
                tx.entries[i].status = .restored
            } catch {
                tx.entries[i].message = (tx.entries[i].message ?? "") + " | restauração falhou: \(error)"
            }
        }
        tx.state = .rolledBack
        try finish(&tx, message: nil)
    }

    private func finish(_ tx: inout ChangeTransaction, message: String?) throws {
        tx.finishedAt = Date()
        try journal.save(tx)
    }

    /// Restaura uma transação inteira ou apenas as entradas indicadas.
    /// Gera uma nova transação do tipo `.restore` e marca as entradas de origem.
    @discardableResult
    public func restore(transactionID: UUID, onlyEntries: Set<UUID>? = nil) throws -> ExecutionReport {
        var original = try journal.load(transactionID)
        var tx = ChangeTransaction(kind: .restore, title: "Restaurar: \(original.title)",
                             profileID: original.profileID, restoresTransactionID: original.id)
        try journal.save(tx)
        for entry in original.restorableEntries where onlyEntries?.contains(entry.id) ?? true {
            guard let inverse = entry.inverse else { continue }
            let prior = currentPrior(for: inverse)
            let ok = try run(inverse, prior: prior, in: &tx)
            if ok, let i = original.entries.firstIndex(where: { $0.id == entry.id }) {
                original.entries[i].status = .restored
            }
        }
        try journal.save(original)
        tx.state = tx.entries.contains { $0.status == .failed } ? .failed : .committed
        try finish(&tx, message: nil)
        return ExecutionReport(transaction: tx)
    }

    /// Para transações interrompidas: desfaz o que pode ter sido aplicado.
    /// Inversas são idempotentes, então é seguro mesmo para entradas `pending`.
    @discardableResult
    public func recoverInterrupted(_ id: UUID) throws -> ExecutionReport {
        var tx = try journal.load(id)
        guard tx.state == .open else { return ExecutionReport(transaction: tx) }
        try rollback(&tx)
        return ExecutionReport(transaction: tx)
    }

    private func currentPrior(for op: SystemOperation) -> PriorState {
        switch op {
        case .disableService(let l, let d), .enableService(let l, let d):
            let disabled: Bool? = try? backend.isServiceDisabled(label: l, domain: d)
            return .service(disabled: disabled)
        case .setPreference(let t, _):
            return .preference((try? backend.readPreference(t)) ?? .absent)
        case .quarantine(let p), .restoreFromQuarantine(_, let p):
            return .file(existed: backend.fileExists(atPath: p))
        }
    }
}
