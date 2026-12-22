import Foundation

public enum CatalogError: Error, CustomStringConvertible {
    case missingResource(String)
    case unsupportedSchema(String, Int)
    case invalidEntry(String)

    public var description: String {
        switch self {
        case .missingResource(let n): return "Recurso do catálogo ausente: \(n)"
        case .unsupportedSchema(let n, let v): return "Versão de esquema não suportada em \(n): \(v)"
        case .invalidEntry(let m): return "Entrada inválida no catálogo: \(m)"
        }
    }
}

/// Catálogo unificado: serviços launchd, ajustes de preferências e recursos
/// da Apple Intelligence. Somente dados; nada aqui executa comandos.
public struct Catalog: Sendable {
    public static let supportedSchemaVersion = 1

    public var catalogVersion: String
    public var serviceCategories: [ServiceCategory]
    public var services: [ServiceEntry]
    public var tweakCategories: [TweakCategory]
    public var tweaks: [Tweak]
    public var aiFeatures: [AIFeature]
    public var aiModelSets: [AIModelSet]
    public var aiDownloadBlock: AIDownloadBlock

    /// Serviços que gravam os relatórios de falha e de travamento. Sem eles não dá para descobrir por que
    /// um app fechou ou o Mac reiniciou: ficam fora dos perfis e o app avisa quando estão desligados.
    public static let crashReporting = [
        "com.apple.ReportCrash", "com.apple.spindump", "com.apple.spindump_agent",
        "com.apple.osanalytics.osanalyticshelper", "com.apple.CrashReporterSupportHelper", "com.apple.diagnosticd",
    ]

    public func service(label: String) -> ServiceEntry? { services.first { $0.label == label } }
    public func tweak(id: String) -> Tweak? { tweaks.first { $0.id == id } }
    public func aiFeature(id: String) -> AIFeature? { aiFeatures.first { $0.id == id } }
    public func serviceCategory(id: String) -> ServiceCategory? { serviceCategories.first { $0.id == id } }

    /// O que uma operação significa, em uma frase simples, quando o catálogo conhece o item.
    public func summary(of operation: SystemOperation) -> LocalizedText? {
        switch operation {
        case .disableService(let label, _), .enableService(let label, _):
            return service(label: label)?.summary
        case .setPreference(let target, let value):
            return tweaks.first { $0.changes.contains(.preference(target, value)) }?.title
        default:
            return nil
        }
    }

    /// Conjuntos de modelos que podem ser removidos quando os recursos de
    /// `kept` ficam ligados: um conjunto ainda usado por um recurso mantido fica.
    public func modelSetsRemovable(keeping kept: Set<String>, on version: MacOSVersion) -> [AIModelSet] {
        let available = aiFeatures.filter { $0.isAvailable(on: version) }
        return aiModelSets.filter { set in
            let users = available.filter { $0.modelSets.contains(set.id) }
            return !users.isEmpty && users.allSatisfy { !kept.contains($0.id) }
        }
    }

    // MARK: Carregamento

    /// Nome do pacote de recursos gerado pelo SwiftPM para este alvo.
    public static let resourceBundleName = "DebloatCore_MacVeyraCore.bundle"

    public static func loadBundled() throws -> Catalog {
        try load(from: resourceBundle())
    }

    /// Pacote com os JSON do núcleo. Dentro do .app ele fica em Contents/Resources; o acessor
    /// `Bundle.module` do SwiftPM procura na raiz do .app, onde a assinatura de código não
    /// permite arquivos. Por isso Resources vem primeiro.
    public static func resourceBundle() throws -> Bundle {
        let executableDirectory = Bundle.main.executableURL?.deletingLastPathComponent()
        let contents = executableDirectory?.deletingLastPathComponent()
        let resourceDirectories = [Bundle.main.resourceURL, executableDirectory,
                                   contents?.appendingPathComponent("Resources")].compactMap { $0 }
        for directory in resourceDirectories {
            if let bundle = Bundle(url: directory.appendingPathComponent(resourceBundleName)) {
                return bundle
            }
        }
        if contents?.lastPathComponent == "Contents", contents?.deletingLastPathComponent().pathExtension == "app" {
            throw CatalogError.missingResource(resourceBundleName)
        }
        return Bundle.module
    }

    public static func load(from bundle: Bundle) throws -> Catalog {
        func data(_ name: String) throws -> Data {
            guard let url = bundle.url(forResource: name, withExtension: "json") else {
                throw CatalogError.missingResource(name + ".json")
            }
            return try Data(contentsOf: url)
        }
        return try decode(services: data("services"), categories: data("categories"),
                          tweaks: data("tweaks"), ai: data("ai-features"))
    }

    public static func decode(services: Data, categories: Data, tweaks: Data, ai: Data) throws -> Catalog {
        let dec = JSONDecoder()
        let s = try dec.decode(ServicesDocument.self, from: services)
        let c = try dec.decode(CategoriesDocument.self, from: categories)
        let t = try dec.decode(TweaksDocument.self, from: tweaks)
        let a = try dec.decode(AIDocument.self, from: ai)
        for (name, v) in [("services", s.schemaVersion), ("categories", c.schemaVersion),
                          ("tweaks", t.schemaVersion), ("ai-features", a.schemaVersion)]
        where v != supportedSchemaVersion {
            throw CatalogError.unsupportedSchema(name, v)
        }
        let catalog = Catalog(catalogVersion: s.catalogVersion, serviceCategories: c.categories,
                              services: s.services, tweakCategories: t.categories, tweaks: t.tweaks,
                              aiFeatures: a.features, aiModelSets: a.modelSets, aiDownloadBlock: a.downloadBlock)
        try catalog.validate()
        return catalog
    }

    /// Recusa catálogos com rótulos inválidos, ids duplicados, categorias
    /// inexistentes ou serviços protegidos.
    public func validate() throws {
        var ids = Set<String>()
        let categoryIDs = Set(serviceCategories.map(\.id))
        for s in services {
            guard ids.insert(s.id).inserted else { throw CatalogError.invalidEntry("id duplicado \(s.id)") }
            guard OperationValidator.isValidLabel(s.label) else { throw CatalogError.invalidEntry("rótulo \(s.label)") }
            guard categoryIDs.contains(s.category) else { throw CatalogError.invalidEntry("categoria \(s.category)") }
            if ProtectedServices.labels.contains(s.label) { throw CatalogError.invalidEntry("serviço protegido \(s.label)") }
        }
        let tweakCats = Set(tweakCategories.map(\.id))
        for t in tweaks {
            guard ids.insert(t.id).inserted else { throw CatalogError.invalidEntry("id duplicado \(t.id)") }
            guard tweakCats.contains(t.category) else { throw CatalogError.invalidEntry("categoria \(t.category)") }
            for change in t.changes {
                switch change {
                case .restriction(let k):
                    guard OperationValidator.isValidPreferenceKey(k) else { throw CatalogError.invalidEntry("chave \(k)") }
                case .preference(let target, _):
                    guard OperationValidator.isValidPreferenceDomain(target.domain),
                          OperationValidator.isValidPreferenceKey(target.key)
                    else { throw CatalogError.invalidEntry("preferência \(target)") }
                case .managedPreference(let d, let k, _):
                    guard OperationValidator.isValidPreferenceDomain(d), OperationValidator.isValidPreferenceKey(k)
                    else { throw CatalogError.invalidEntry("preferência gerenciada \(d) \(k)") }
                }
            }
        }
        let setIDs = Set(aiModelSets.map(\.id))
        for f in aiFeatures {
            guard ids.insert("ai." + f.id).inserted else { throw CatalogError.invalidEntry("id duplicado \(f.id)") }
            for m in f.modelSets where !setIDs.contains(m) {
                throw CatalogError.invalidEntry("conjunto de modelos \(m) em \(f.id)")
            }
        }
    }
}
