import Foundation

/// Perfil de otimização em JSON versionado (seção 25). Contém apenas
/// referências a itens do catálogo; nenhum campo aceita comandos.
public struct OptimizationProfile: Codable, Hashable, Sendable, Identifiable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var id: String
    public var name: LocalizedText
    public var summary: LocalizedText
    public var builtIn: Bool
    /// Versão do perfil, incrementada a cada edição salva.
    public var revision: Int
    public var basedOn: String?
    /// Rótulos launchd a desativar.
    public var disabledServices: [String]
    /// Ajustes de preferência aplicados diretamente (os que viram mobileconfig
    /// são incluídos no perfil de configuração exportado).
    public var tweaks: [String]
    /// Recursos de Apple Intelligence a desligar (via mobileconfig).
    public var disabledAIFeatures: [String]
    /// Recursos que o usuário quer preservar, independentemente do perfil.
    public var protectedFeatures: [String]
    /// Nível máximo de risco aceito pelo perfil.
    public var maximumRisk: RiskLevel
    public var updatedAt: Date?

    public init(id: String, name: LocalizedText, summary: LocalizedText, builtIn: Bool = false, revision: Int = 1,
                basedOn: String? = nil, disabledServices: [String] = [], tweaks: [String] = [],
                disabledAIFeatures: [String] = [], protectedFeatures: [String] = [], maximumRisk: RiskLevel = .medium,
                updatedAt: Date? = nil) {
        self.schemaVersion = Self.currentSchemaVersion
        self.id = id
        self.name = name
        self.summary = summary
        self.builtIn = builtIn
        self.revision = revision
        self.basedOn = basedOn
        self.disabledServices = disabledServices
        self.tweaks = tweaks
        self.disabledAIFeatures = disabledAIFeatures
        self.protectedFeatures = protectedFeatures
        self.maximumRisk = maximumRisk
        self.updatedAt = updatedAt
    }

    /// Cópia editável de um perfil (embutido ou não).
    public func duplicate(newID: String, name: LocalizedText) -> OptimizationProfile {
        var p = self
        p.id = newID
        p.name = name
        p.builtIn = false
        p.revision = 1
        p.basedOn = id
        p.updatedAt = Date()
        return p
    }
}

public enum ProfileError: Error, CustomStringConvertible, Equatable {
    case unsupportedSchema(Int)
    case unexpectedField(String)
    case unknownService(String)
    case unknownTweak(String)
    case unknownAIFeature(String)
    case riskAboveLimit(String, RiskLevel)
    case notAllowedInProfiles(String)
    case invalidID(String)
    case tooLarge

    public var description: String {
        switch self {
        case .unsupportedSchema(let v): return "Versão de perfil não suportada: \(v)"
        case .unexpectedField(let f): return "Campo não permitido no perfil: \(f)"
        case .unknownService(let s): return "Serviço fora do catálogo: \(s)"
        case .unknownTweak(let t): return "Ajuste fora do catálogo: \(t)"
        case .unknownAIFeature(let f): return "Recurso de IA desconhecido: \(f)"
        case .riskAboveLimit(let s, let r): return "\(s) tem risco \(r.rawValue), acima do limite do perfil"
        case .notAllowedInProfiles(let s): return "\(s) não pode fazer parte de perfis"
        case .invalidID(let id): return "Identificador de perfil inválido: \(id)"
        case .tooLarge: return "O arquivo de perfil excede o limite de 1 MiB."
        }
    }
}

/// Validação e importação segura de perfis.
public struct ProfileValidator: Sendable {
    public static let maximumImportBytes = 1_048_576
    public var catalog: Catalog

    public init(catalog: Catalog) { self.catalog = catalog }

    static let allowedFields: Set<String> = [
        "schemaVersion", "id", "name", "summary", "builtIn", "revision", "basedOn", "disabledServices",
        "tweaks", "disabledAIFeatures", "protectedFeatures", "maximumRisk", "updatedAt",
    ]

    /// Importa um perfil externo. Campos desconhecidos (ex.: "script", "command")
    /// são recusados em vez de ignorados.
    public func importProfile(_ data: Data) throws -> OptimizationProfile {
        guard data.count <= Self.maximumImportBytes else { throw ProfileError.tooLarge }
        let obj = try JSONSerialization.jsonObject(with: data)
        guard let dict = obj as? [String: Any] else { throw ProfileError.unexpectedField("(raiz)") }
        for k in dict.keys where !Self.allowedFields.contains(k) { throw ProfileError.unexpectedField(k) }
        for field in ["name", "summary"] {
            if let text = dict[field] as? [String: Any] {
                for key in text.keys where key != "pt-BR" && key != "en" {
                    throw ProfileError.unexpectedField("\(field).\(key)")
                }
            }
        }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        var p = try dec.decode(OptimizationProfile.self, from: data)
        p.builtIn = false
        // Perfis e backups antigos podem trazer serviços que o catálogo passou a preservar.
        // Eles saem da lista em vez de tornar o perfil ilegível.
        p.disabledServices.removeAll { catalog.service(label: $0)?.autoProfilesAllowed == false }
        try validate(p)
        return p
    }

    public func importProfile(from url: URL) throws -> OptimizationProfile {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        return try importProfile(file.read(upToCount: Self.maximumImportBytes + 1) ?? Data())
    }

    public func validate(_ p: OptimizationProfile) throws {
        guard p.schemaVersion == OptimizationProfile.currentSchemaVersion else {
            throw ProfileError.unsupportedSchema(p.schemaVersion)
        }
        guard OperationValidator.isValidLabel(p.id) else { throw ProfileError.invalidID(p.id) }
        for label in p.disabledServices {
            guard let s = catalog.service(label: label) else { throw ProfileError.unknownService(label) }
            guard s.autoProfilesAllowed else { throw ProfileError.notAllowedInProfiles(label) }
            if s.risk > p.maximumRisk { throw ProfileError.riskAboveLimit(label, s.risk) }
        }
        for t in p.tweaks where catalog.tweak(id: t) == nil { throw ProfileError.unknownTweak(t) }
        for f in p.disabledAIFeatures + p.protectedFeatures where catalog.aiFeature(id: f) == nil {
            throw ProfileError.unknownAIFeature(f)
        }
    }

    public func export(_ p: OptimizationProfile) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try enc.encode(p)
    }
}

/// Diferenças entre dois perfis, para a tela de comparação.
public struct ProfileComparison: Sendable {
    public var servicesOnlyInA: [String]
    public var servicesOnlyInB: [String]
    public var tweaksOnlyInA: [String]
    public var tweaksOnlyInB: [String]
    public var aiOnlyInA: [String]
    public var aiOnlyInB: [String]

    public init(_ a: OptimizationProfile, _ b: OptimizationProfile) {
        func diff(_ x: [String], _ y: [String]) -> [String] { Set(x).subtracting(y).sorted() }
        servicesOnlyInA = diff(a.disabledServices, b.disabledServices)
        servicesOnlyInB = diff(b.disabledServices, a.disabledServices)
        tweaksOnlyInA = diff(a.tweaks, b.tweaks)
        tweaksOnlyInB = diff(b.tweaks, a.tweaks)
        aiOnlyInA = diff(a.disabledAIFeatures, b.disabledAIFeatures)
        aiOnlyInB = diff(b.disabledAIFeatures, a.disabledAIFeatures)
    }
}
