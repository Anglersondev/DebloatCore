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
        for t in transactions.sorted(by: { $0.happened(before: $1) }) where finished.contains(t.state) {
            for e in t.entries {
                let done = e.attempted != false && (e.status == .verified || e.status == .applied)
                switch e.operation {
                // "Já estava aplicado" também conta: o perfil pediu o serviço desligado.
                case .disableService(let label, .user) where done || (t.kind == .apply && t.state != .rolledBack && e.status == .skipped):
                    let target = Target(label: label, domain: .user)
                    if wanted.insert(target).inserted { order.append(target) }
                // Voltar ao padrão também encerra o cuidado com o que o macOS já tinha religado sozinho.
                case .enableService(let label, .user) where done || (t.kind == .apply && t.state != .rolledBack && e.status == .skipped):
                    wanted.remove(Target(label: label, domain: .user))
                default:
                    break
                }
            }
        }
        return order.filter { wanted.contains($0) }
    }

    /// Ajustes de preferência que o DebloatCore gravou e que ninguém restaurou, com o último valor
    /// pedido. Atualizações do macOS costumam desfazer alguns deles. Só do usuário (inclusive
    /// ByHost): `/Library/Preferences` exige o helper.
    public static func desiredPreferences(from transactions: [ChangeTransaction]) -> [(target: PreferenceTarget, value: PreferenceValue)] {
        var order: [PreferenceTarget] = []
        var wanted: [PreferenceTarget: PreferenceValue] = [:]
        let finished: Set<TransactionState> = [.committed, .failed, .rolledBack]
        for t in transactions.sorted(by: { $0.happened(before: $1) }) where finished.contains(t.state) {
            for e in t.entries {
                guard case .setPreference(let target, let value) = e.operation, target.scope != .system else { continue }
                let done = e.attempted != false && (e.status == .verified || e.status == .applied)
                switch t.kind {
                case .restore where done:
                    // Restaurado pelo usuário: o DebloatCore deixa de cuidar dessa chave.
                    wanted.removeValue(forKey: target)
                case .apply where done || (t.state != .rolledBack && e.status == .skipped):
                    if value == .absent { wanted.removeValue(forKey: target); continue }
                    wanted[target] = value
                    if !order.contains(target) { order.append(target) }
                default:
                    break
                }
            }
        }
        return order.compactMap { target in wanted[target].map { (target: target, value: $0) } }
    }

    /// Plano de reaplicação. O planejador marca como "já aplicado" o que continua
    /// desativado, então executar o plano só toca no que o sistema reativou.
    /// `includePreferences` também confere os ajustes de preferência (usado pelo app, depois de
    /// uma atualização do macOS); o agente de login continua só com os serviços.
    public static func plan(transactions: [ChangeTransaction], catalog: Catalog,
                            planner: OperationPlanner, backend: SystemBackend,
                            includePreferences: Bool = false) -> OperationPlan {
        var requests = desiredDisabled(from: transactions).compactMap { target -> (operation: SystemOperation, risk: RiskLevel, service: ServiceEntry?)? in
            let service = catalog.service(label: target.label)
            // A catalog update may move services from a built-in preset to individual selection.
            guard service?.autoProfilesAllowed != false else { return nil }
            return (.disableService(label: target.label, domain: target.domain), service?.risk ?? .low, service)
        }
        if includePreferences {
            for (target, value) in desiredPreferences(from: transactions) {
                requests.append((operation: .setPreference(target, value), risk: .low, service: nil))
            }
        }
        return planner.plan(title: transactionTitle, requests: requests, backend: backend)
    }
}
