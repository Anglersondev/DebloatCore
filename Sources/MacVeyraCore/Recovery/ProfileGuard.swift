import Foundation

/// Mantém o perfil depois de reiniciar: descobre, pelo diário, quais serviços do
/// usuário o DebloatCore desativou (e não foram restaurados) e monta um plano que
/// só reaplica o que voltou a ficar ativo. Ideia do mac-os-debloat (MIT), que usa
/// um daemon de inicialização; aqui é um agente de login do próprio usuário, sem root.
public enum ProfileGuard {
    public struct Target: Hashable, Sendable {
        public var label: String
        public var domain: LaunchdDomainKind
    }

    public static let transactionTitle = "Manter perfil após reiniciar"

    /// Percorre o diário do mais antigo ao mais recente. Uma desativação confirmada (ou que já estava feita) entra,
    /// uma ativação confirmada (inclusive de uma restauração) sai. Transações abertas ou
    /// interrompidas são ignoradas. Só o domínio do usuário: o do sistema exige o helper.
    public static func desiredDisabled(from transactions: [ChangeTransaction]) -> [Target] {
        var order: [Target] = []
        var wanted = Set<Target>()
        let finished: Set<TransactionState> = [.committed, .failed, .rolledBack]
        for t in transactions.sorted(by: { $0.createdAt < $1.createdAt }) where finished.contains(t.state) {
            for e in t.entries {
                let done = e.attempted != false && (e.status == .verified || e.status == .applied)
                switch e.operation {
                // "Já estava aplicado" também conta: o perfil pediu o serviço desligado.
                case .disableService(let label, .user) where done || (t.kind == .apply && t.state != .rolledBack && e.status == .skipped):
                    let target = Target(label: label, domain: .user)
                    if wanted.insert(target).inserted { order.append(target) }
                case .enableService(let label, .user) where done:
                    wanted.remove(Target(label: label, domain: .user))
                default:
                    break
                }
            }
        }
        return order.filter { wanted.contains($0) }
    }

    /// Plano de reaplicação. O planejador marca como "já aplicado" o que continua
    /// desativado, então executar o plano só toca no que o sistema reativou.
    public static func plan(transactions: [ChangeTransaction], catalog: Catalog,
                            planner: OperationPlanner, backend: SystemBackend) -> OperationPlan {
        let requests = desiredDisabled(from: transactions).map { target -> (operation: SystemOperation, risk: RiskLevel, service: ServiceEntry?) in
            let service = catalog.service(label: target.label)
            return (.disableService(label: target.label, domain: target.domain), service?.risk ?? .low, service)
        }
        return planner.plan(title: transactionTitle, requests: requests, backend: backend)
    }
}
