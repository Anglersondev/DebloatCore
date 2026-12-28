import Foundation

/// Volta ao padrão do macOS sem depender de backup nem do Histórico: compara o estado atual com o que a
/// Apple declara. Serviços voltam ao valor do próprio plist; nos ajustes, o padrão é a chave não existir.
public enum FactoryDefaults {
    public struct Request: Equatable, Sendable {
        /// Mudanças que o app faz com a conta da pessoa.
        public var operations: [SystemOperation]
        /// Serviços do sistema desligados: o macOS pede senha de administrador.
        public var systemServices: [String]

        public var isEmpty: Bool { operations.isEmpty && systemServices.isEmpty }

        /// Uma linha para colar no Terminal. Só entram rótulos validados, sem caracteres de shell.
        public var systemCommand: String? {
            let labels = systemServices.filter(FactoryDefaults.isShellSafe)
            guard !labels.isEmpty else { return nil }
            return "for s in \(labels.joined(separator: " ")); do sudo launchctl enable \"system/$s\"; done"
        }
    }

    public static let transactionTitle = LocalizedText(ptBR: "Padrão do macOS", en: "macOS defaults")

    /// A Apple já entrega estes desligados por uma marca do launchd, não pelo plist.
    static let shippedDisabled: Set<String> = [
        "com.apple.appleseed.seedusaged", "com.apple.appleseed.seedusaged.postinstall", "com.apple.CSCSupportd",
        "com.apple.ManagedClientAgent.enrollagent", "com.apple.FolderActionsDispatcher", "com.apple.ScriptMenuApp",
        "com.apple.symptomsd-diag",
    ]

    /// `transactions` é opcional: com o Histórico, entram também itens fora do catálogo e o DebloatCore
    /// deixa de reaplicar o que ele mesmo tinha desligado.
    public static func request(catalog: Catalog, transactions: [ChangeTransaction] = [], backend: SystemBackend,
                               services: Bool = true, settings: Bool = true) -> Request {
        var operations: [SystemOperation] = []
        var system: [String] = []
        if services {
            let recorded = ProfileGuard.desiredDisabled(from: transactions).map(\.label)
            var seen = Set<String>()
            for label in catalog.services.map(\.label) + recorded where seen.insert(label).inserted && !shippedDisabled.contains(label) {
                for domain in backend.serviceDomains(label: label)
                where backend.serviceDisabledByDefault(label: label, domain: domain) == false {
                    guard let disabled = try? backend.isServiceDisabled(label: label, domain: domain) else { continue }
                    if domain == .system {
                        if disabled { system.append(label) }
                    } else if disabled || recorded.contains(label) {
                        // Já ligado mas registrado: entra para o item de login não desligar de novo.
                        operations.append(.enableService(label: label, domain: domain))
                    }
                }
            }
        }
        if settings {
            var candidates: [(PreferenceTarget, PreferenceValue, recorded: Bool)] = []
            for tweak in catalog.tweaks {
                for case .preference(let target, let value) in tweak.changes { candidates.append((target, value, false)) }
            }
            candidates += ProfileGuard.desiredPreferences(from: transactions).map { ($0.target, $0.value, true) }
            var seen = Set<PreferenceTarget>()
            for (target, value, recorded) in candidates where target.scope != .system {
                guard let current = try? backend.readPreference(target) else { continue }
                // Um valor diferente do que o DebloatCore grava é escolha da pessoa e fica.
                guard current == value || (recorded && current == .absent) else { continue }
                if seen.insert(target).inserted { operations.append(.setPreference(target, .absent)) }
            }
            for id in ignoredExtensions(in: transactions)
            where (try? backend.extensionElection(id: id)) == .some(.ignore) {
                operations.append(.setExtension(id: id, election: .default))
            }
        }
        return Request(operations: operations, systemServices: system.sorted())
    }

    /// Extensões que o DebloatCore desligou e que ninguém religou por ele.
    static func ignoredExtensions(in transactions: [ChangeTransaction]) -> [String] {
        var off: [String] = []
        for t in transactions.sorted(by: { $0.happened(before: $1) }) {
            for e in t.entries where e.status == .verified || e.status == .applied {
                guard case .setExtension(let id, let election) = e.operation else { continue }
                off.removeAll { $0 == id }
                if election == .ignore { off.append(id) }
            }
        }
        return off
    }

    static func isShellSafe(_ label: String) -> Bool {
        OperationValidator.isValidLabel(label) && label.unicodeScalars.allSatisfy {
            ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "." || $0 == "-" || $0 == "_"
        }
    }

    /// O que nenhuma opção sem backup consegue devolver.
    public static let limits: [LocalizedText] = [
        LocalizedText(ptBR: "Perfil .mobileconfig instalado (Apple Intelligence e restrições): remova em Ajustes do Sistema › Geral › Gerenciamento de Dispositivos.",
                      en: "An installed .mobileconfig profile (Apple Intelligence and restrictions): remove it in System Settings › General › Device Management."),
        LocalizedText(ptBR: "Valores pessoais que você tinha antes: sem backup, o ajuste volta ao padrão da Apple, não ao seu valor antigo.",
                      en: "Personal values you had before: without a backup, a setting returns to Apple's default, not to your old value."),
        LocalizedText(ptBR: "Apps removidos: volte pelo Histórico (quarentena), pela Lixeira ou pela App Store.",
                      en: "Removed apps: bring them back from History (quarantine), the Trash or the App Store."),
        LocalizedText(ptBR: "Caches e modelos de IA apagados: os apps e o macOS recriam ou baixam de novo quando precisam.",
                      en: "Deleted caches and AI models: apps and macOS rebuild or download them when needed."),
        LocalizedText(ptBR: "Ajustes de repouso mudados pelo Terminal: use sudo pmset restoredefaults.",
                      en: "Sleep settings changed in Terminal: use sudo pmset restoredefaults."),
    ]
}
