import Foundation

/// Perfis iniciais (seção 25), montados a partir das regras do catálogo para
/// acompanhar automaticamente novas versões dele.
public enum BuiltInProfiles {
    static func services(_ c: Catalog, categories: Set<String>? = nil, excluding: Set<String> = [],
                         maxRisk: RiskLevel) -> [String] {
        c.services.filter { s in
            s.autoProfilesAllowed && s.risk <= maxRisk && !excluding.contains(s.category)
                && (categories?.contains(s.category) ?? true)
        }.map(\.label)
    }

    static func tweaks(_ c: Catalog, categories: Set<String>, except: Set<String> = []) -> [String] {
        c.tweaks.filter { categories.contains($0.category) && !except.contains($0.id) }.map(\.id)
    }

    static let privacyTweaks: Set<String> = ["privacy"]
    static let lightTweaks: Set<String> = ["privacy", "desktop", "finder", "dock"]
    static func allAI(_ c: Catalog) -> [String] { c.aiFeatures.map(\.id) }

    public static func all(_ c: Catalog) -> [OptimizationProfile] {
        // Ajustes que mudam o comportamento de forma perceptível ficam fora dos perfis automáticos.
        let opinionated: Set<String> = ["privacy.safari-suggestions", "privacy.game-center", "apps.music-service",
                                        "typing.key-repeat", "typing.autocorrect", "typing.auto-capitalize",
                                        "finder.hidden-files"]
        let telemetry: Set<String> = ["telemetry", "advertising"]
        let ai: Set<String> = ["apple-intelligence", "siri-voice"]
        let graphics: Set<String> = ["graphics", "dock", "desktop"]
        let devKeep: Set<String> = ["developer", "spotlight", "icloud", "safari-webkit"]

        func p(_ id: String, _ pt: String, _ en: String, _ dpt: String, _ den: String, risk: RiskLevel,
               services: [String] = [], tweaks: [String] = [], ai: [String] = []) -> OptimizationProfile {
            OptimizationProfile(id: id, name: LocalizedText(ptBR: pt, en: en), summary: LocalizedText(ptBR: dpt, en: den),
                                builtIn: true, disabledServices: services, tweaks: tweaks, disabledAIFeatures: ai,
                                maximumRisk: risk)
        }

        return [
            p("safe", "Seguro", "Safe",
              "Seleciona serviços de telemetria e publicidade de risco baixo e ajustes de privacidade. Revise a prévia.",
              "Selects low-risk telemetry and advertising services and privacy settings. Review the preview.",
              risk: .low, services: services(c, categories: telemetry, maxRisk: .low),
              tweaks: tweaks(c, categories: privacyTweaks, except: opinionated)),
            p("balanced", "Equilibrado", "Balanced",
              "Telemetria, sugestões e serviços opcionais de risco baixo ou médio.",
              "Telemetry, suggestions and optional services of low or medium risk.",
              risk: .medium, services: services(c, maxRisk: .medium),
              tweaks: tweaks(c, categories: lightTweaks, except: opinionated)),
            p("extreme", "Extremo", "Extreme",
              "Agressivo: desliga todos os serviços opcionais até risco alto. Nunca toca em segurança, energia, backup ou busca. Revise a prévia.",
              "Aggressive: turns off every optional service up to high risk. Never touches security, power, backup or search. Review the preview.",
              risk: .high, services: services(c, maxRisk: .high),
              tweaks: tweaks(c, categories: lightTweaks.union(graphics), except: opinionated), ai: allAI(c)),
            p("extreme-developer", "Extremo para desenvolvedores", "Extreme Developer",
              "Como o Extremo, mas preserva ferramentas de desenvolvimento, iCloud, Safari/WebKit e busca.",
              "Like Extreme, but keeps developer tools, iCloud, Safari/WebKit and search.",
              risk: .high, services: services(c, excluding: devKeep, maxRisk: .high),
              tweaks: tweaks(c, categories: lightTweaks.union(graphics).union(["typing"]), except: ["typing.key-repeat"]),
              ai: allAI(c)),
            p("ai-free", "Sem IA", "AI Free",
              "Desliga Apple Intelligence, Siri e seus serviços, e bloqueia os recursos de IA por perfil de configuração.",
              "Turns off Apple Intelligence, Siri and their services, and blocks AI features with a configuration profile.",
              risk: .high, services: services(c, categories: ai, maxRisk: .high), ai: allAI(c)),
            p("maximum-privacy", "Privacidade máxima", "Maximum Privacy",
              "Telemetria, publicidade, sugestões e análise de mídia desligadas, e todos os ajustes de privacidade.",
              "Telemetry, advertising, suggestions and media analysis off, plus every privacy setting.",
              risk: .high, services: services(c, categories: telemetry.union(["suggestions", "media-analysis"]), maxRisk: .high),
              tweaks: tweaks(c, categories: privacyTweaks)),
            p("battery-saver", "Economia de bateria", "Battery Saver",
              "Reduz atividade em segundo plano (análise de fotos, sugestões, telemetria) e animações.",
              "Reduces background activity (photo analysis, suggestions, telemetry) and animations.",
              risk: .medium, services: services(c, categories: telemetry.union(["suggestions", "media-analysis", "entertainment"]), maxRisk: .medium),
              tweaks: tweaks(c, categories: graphics)),
            p("workstation", "Estação de trabalho", "Workstation",
              "Equilibrado, com Finder e Dock ajustados para produtividade.",
              "Balanced, with Finder and Dock tuned for productivity.",
              risk: .medium, services: services(c, excluding: ["developer"], maxRisk: .medium),
              tweaks: tweaks(c, categories: ["privacy", "finder", "dock", "desktop"], except: opinionated)),
            p("low-latency", "Baixa latência", "Low Latency",
              "Menos animações e trabalho gráfico, e menos tarefas de fundo disputando CPU.",
              "Fewer animations and less graphics work, and fewer background tasks competing for CPU.",
              risk: .medium, services: services(c, categories: telemetry.union(["media-analysis", "suggestions"]), maxRisk: .medium),
              tweaks: tweaks(c, categories: graphics)),
            p("minimal-desktop", "Mesa mínima", "Minimal Desktop",
              "Mesa e Dock limpos: sem widgets, recentes e animações.",
              "Clean desktop and Dock: no widgets, recents or animations.",
              risk: .low, tweaks: tweaks(c, categories: graphics)),
            p("multitasking", "Multitarefa", "Multitasking",
              "Para muitos apps abertos: corta serviços de fundo que disputam memória e CPU, sem fechar seus apps.",
              "For many open apps: cuts background services that compete for memory and CPU, without closing your apps.",
              risk: .medium, services: services(c, excluding: ["continuity"], maxRisk: .medium),
              tweaks: tweaks(c, categories: graphics.union(["privacy"]), except: opinionated)),
            p("multitasking-ai-dev", "Multitarefa extrema: Codex, Claude, Canva e navegador",
              "Extreme multitasking: Codex, Claude, Canva and browser",
              "Pensado para Codex, Claude, Canva e várias abas pesadas: Apple Intelligence, telemetria, sugestões e análise de mídia fora; preserva busca, iCloud e Safari/WebKit.",
              "Built for Codex, Claude, Canva and many heavy tabs: Apple Intelligence, telemetry, suggestions and media analysis off; keeps search, iCloud and Safari/WebKit.",
              risk: .high,
              services: services(c, categories: telemetry.union(ai).union(["suggestions", "media-analysis", "entertainment", "games", "legacy-hardware"]), maxRisk: .high),
              tweaks: tweaks(c, categories: graphics.union(["privacy"]), except: opinionated), ai: allAI(c)),
            p("custom", "Personalizado", "Custom",
              "Comece do zero e escolha cada item.", "Start from scratch and pick every item.", risk: .high),
        ]
    }
}

/// Converte um perfil em pedidos para o planejador e em um pedido de mobileconfig.
public struct ProfileCompiler: Sendable {
    public var catalog: Catalog

    public init(catalog: Catalog) { self.catalog = catalog }

    public func operations(for profile: OptimizationProfile, backend: SystemBackend)
        -> [(operation: SystemOperation, risk: RiskLevel, service: ServiceEntry?)] {
        var out: [(operation: SystemOperation, risk: RiskLevel, service: ServiceEntry?)] = []
        for label in profile.disabledServices {
            guard let s = catalog.service(label: label) else { continue }
            let domains = backend.serviceDomains(label: label)
            if domains.isEmpty {
                // Mantém o item no plano para que apareça como "não existe nesta versão".
                out.append((operation: .disableService(label: label, domain: .user), risk: s.risk, service: s))
            }
            for d in domains { out.append((operation: .disableService(label: label, domain: d), risk: s.risk, service: s)) }
        }
        for id in profile.tweaks {
            guard let t = catalog.tweak(id: id) else { continue }
            for change in t.changes {
                if case .preference(let target, let value) = change {
                    out.append((operation: .setPreference(target, value), risk: .low, service: nil))
                }
            }
        }
        return out
    }

    public func plan(for profile: OptimizationProfile, with planner: OperationPlanner,
                     backend: SystemBackend) -> OperationPlan {
        let requests = operations(for: profile, backend: backend)
        let protectedCategories = profile.protectedFeatures.reduce(into: Set<String>()) { categories, feature in
            categories.formUnion(ConflictDetector.featureDependencies[feature] ?? [])
        }
        let unsupported = Set(profile.tweaks.compactMap { catalog.tweak(id: $0) }
            .filter { !$0.isAvailable(on: planner.context.macOS) }
            .flatMap(\.changes).compactMap { change -> SystemOperation? in
                guard case .preference(let target, let value) = change else { return nil }
                return .setPreference(target, value)
            })
        var blocked: [SystemOperation: BlockReason] = [:]
        for request in requests {
            if let service = request.service, protectedCategories.contains(service.category) {
                blocked[request.operation] = .conflict("o serviço participa de um recurso que o perfil preserva")
            } else if request.risk > profile.maximumRisk {
                blocked[request.operation] = .incompatible("risco acima do limite do perfil")
            } else if unsupported.contains(request.operation) {
                blocked[request.operation] = .incompatible("ajuste indisponível no macOS \(planner.context.macOS)")
            }
        }
        return planner.plan(title: profile.name.localized, profileID: profile.id, requests: requests,
                            blockedOperations: blocked, backend: backend)
    }

    /// Parte do perfil que só existe como perfil de configuração, ou `nil` se não houver.
    public func mobileConfigRequest(for profile: OptimizationProfile) -> MobileConfigRequest? {
        let ai = Set(profile.disabledAIFeatures).subtracting(profile.protectedFeatures)
        let tweaks = profile.tweaks.filter { id in
            catalog.tweak(id: id)?.changes.contains { $0.needsConfigurationProfile } ?? false
        }
        guard !ai.isEmpty || !tweaks.isEmpty else { return nil }
        return MobileConfigRequest(displayName: "\(AppIdentity.name): \(profile.name.localized)", slug: profile.id,
                                   disabledAIFeatures: ai, tweaks: Set(tweaks))
    }
}
