import Foundation

public struct Conflict: Hashable, Sendable, CustomStringConvertible {
    public enum Kind: String, Sendable {
        case duplicate
        case contradictory
        case dependency
        case obsolete
        case otherTool
    }
    public var kind: Kind
    public var subject: String
    public var message: String
    public var description: String { "[\(kind.rawValue)] \(subject): \(message)" }
}

/// Motor central de conflitos e compatibilidade (seção 28).
public struct ConflictDetector: Sendable {
    public var catalog: Catalog

    public init(catalog: Catalog) { self.catalog = catalog }

    /// Recursos de IA que dependem de serviços de uma categoria.
    static let featureDependencies: [String: Set<String>] = [
        "siri": ["siri-voice", "apple-intelligence"],
        "writing-tools": ["apple-intelligence"],
        "genmoji": ["apple-intelligence"],
        "image-playground": ["apple-intelligence"],
        "mail": ["apple-intelligence"],
        "notification-summaries": ["apple-intelligence"],
        "messages-summaries": ["apple-intelligence"],
        "safari-summaries": ["apple-intelligence"],
        "notes-summaries": ["apple-intelligence"],
    ]

    public func conflicts(in profile: OptimizationProfile, macOS: MacOSVersion = .current) -> [Conflict] {
        var out: [Conflict] = []
        // Duplicados.
        for (label, n) in Dictionary(grouping: profile.disabledServices, by: { $0 }).mapValues(\.count) where n > 1 {
            out.append(Conflict(kind: .duplicate, subject: label, message: "aparece \(n) vezes"))
        }
        // Mesma preferência com valores diferentes em ajustes distintos.
        var prefs: [String: (String, PreferenceValue)] = [:]
        for id in profile.tweaks {
            guard let t = catalog.tweak(id: id) else { continue }
            if !t.isAvailable(on: macOS) {
                out.append(Conflict(kind: .obsolete, subject: id, message: "requer macOS \(t.since)"))
            }
            for change in t.changes {
                if case .preference(let target, let v) = change {
                    let k = target.description
                    if let previous = prefs[k], previous.1 != v {
                        out.append(Conflict(kind: .contradictory, subject: k, message: "\(id) e \(previous.0) pedem valores diferentes"))
                    }
                    prefs[k] = (id, v)
                }
            }
        }
        // Recurso protegido cujo serviço será desligado.
        let disabledCategories = Set(profile.disabledServices.compactMap { catalog.service(label: $0)?.category })
        for f in profile.protectedFeatures {
            if profile.disabledAIFeatures.contains(f) {
                out.append(Conflict(kind: .contradictory, subject: f, message: "marcado como protegido e como desligado"))
            }
            let deps = Self.featureDependencies[f] ?? []
            for cat in deps.intersection(disabledCategories) {
                out.append(Conflict(kind: .dependency, subject: f,
                                    message: "você quer manter este recurso, mas o perfil desliga serviços de \(catalog.serviceCategory(id: cat)?.title.localized ?? cat)"))
            }
        }
        for s in profile.disabledServices {
            if let e = catalog.service(label: s), let min = e.minimumMacOS, macOS.major < min {
                out.append(Conflict(kind: .obsolete, subject: s, message: "só existe a partir do macOS \(min)"))
            }
        }
        return out.sorted { $0.subject < $1.subject }
    }

    /// Conflitos ao combinar perfis: uniões são seguras, mas um perfil pode
    /// proteger o que outro desliga.
    public func conflicts(combining profiles: [OptimizationProfile]) -> [Conflict] {
        var merged = OptimizationProfile(id: "combined", name: LocalizedText(ptBR: "Combinado", en: "Combined"),
                                         summary: LocalizedText(ptBR: "", en: ""), maximumRisk: .critical)
        merged.disabledServices = Array(Set(profiles.flatMap(\.disabledServices))).sorted()
        merged.tweaks = Array(Set(profiles.flatMap(\.tweaks))).sorted()
        merged.disabledAIFeatures = Array(Set(profiles.flatMap(\.disabledAIFeatures))).sorted()
        merged.protectedFeatures = Array(Set(profiles.flatMap(\.protectedFeatures))).sorted()
        return conflicts(in: merged)
    }

    /// Serviços já desativados por outra ferramenta (estado observado sem
    /// registro no diário do DebloatCore).
    public func changedByOtherTools(observedDisabled: Set<String>, journal: [ChangeTransaction]) -> [Conflict] {
        let ours = Set(journal.flatMap(\.entries).compactMap { e -> String? in
            if case .disableService(let l, _) = e.operation, e.status == .verified { return l }
            return nil
        })
        return observedDisabled.subtracting(ours).filter { catalog.service(label: $0) != nil }.sorted().map {
            Conflict(kind: .otherTool, subject: $0, message: "desativado fora do DebloatCore (outra ferramenta ou manualmente)")
        }
    }
}
