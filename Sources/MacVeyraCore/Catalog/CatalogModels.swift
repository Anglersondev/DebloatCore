import Foundation

public enum RiskLevel: String, Codable, Hashable, Sendable, CaseIterable, Comparable {
    case low, medium, high, critical

    private var rank: Int {
        switch self {
        case .low: return 0
        case .medium: return 1
        case .high: return 2
        case .critical: return 3
        }
    }

    public static func < (a: RiskLevel, b: RiskLevel) -> Bool { a.rank < b.rank }

    public var title: LocalizedText {
        switch self {
        case .low: return LocalizedText(ptBR: "Baixo", en: "Low")
        case .medium: return LocalizedText(ptBR: "Médio", en: "Medium")
        case .high: return LocalizedText(ptBR: "Alto", en: "High")
        case .critical: return LocalizedText(ptBR: "Crítico", en: "Critical")
        }
    }
}

// MARK: Serviços launchd

public struct ServiceCategory: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var symbol: String
    public var title: LocalizedText
    public var summary: LocalizedText
}

public struct ServiceEntry: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var category: String
    public var risk: RiskLevel
    /// Com o SIP ligado, o launchd reinicia este serviço logo após a desativação.
    public var requiresSIPDisabled: Bool
    public var minimumMacOS: Int?
    /// `false` para serviços que nenhum perfil automático pode incluir.
    public var autoProfilesAllowed: Bool

    /// Nome curto derivado do rótulo (ex.: `com.apple.analyticsd` → `analyticsd`).
    public var shortName: String {
        label.hasPrefix("com.apple.") ? String(label.dropFirst("com.apple.".count)) : label
    }
}

struct ServicesDocument: Codable {
    var schemaVersion: Int
    var catalogVersion: String
    var services: [ServiceEntry]
}

struct CategoriesDocument: Codable {
    var schemaVersion: Int
    var categories: [ServiceCategory]
}

// MARK: Apple Intelligence

public struct ForcedPreference: Codable, Hashable, Sendable {
    public var domain: String
    public var key: String
    public var value: PreferenceValue
}

public struct AIModelSet: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var assetType: String
    /// Nome do conjunto no serviço de assets (Unified Asset Framework); nem sempre igual ao tipo.
    public var assetSet: String?
    public var setName: String { assetSet ?? assetType }
    public var title: LocalizedText
}

public struct AIFeature: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: LocalizedText
    public var summary: LocalizedText
    /// Chaves do payload `com.apple.applicationaccess` que viram `false`.
    public var restrictions: [String]
    /// Preferências forçadas por `com.apple.ManagedClient.preferences`.
    public var forcedPreferences: [ForcedPreference]
    public var modelSets: [String]
    public var since: MacOSVersion

    public func isAvailable(on version: MacOSVersion) -> Bool { version >= since }
}

public struct AIDownloadBlock: Codable, Hashable, Sendable {
    public var domain: String
    public var keyPrefix: String
    public var blockedURL: String
    /// Técnica não documentada pela Apple: sempre marcada como experimental.
    public var experimental: Bool
}

struct AIDocument: Codable {
    var schemaVersion: Int
    var downloadBlock: AIDownloadBlock
    var modelSets: [AIModelSet]
    var features: [AIFeature]
}

// MARK: Ajustes de preferências

public enum TweakChange: Codable, Hashable, Sendable {
    /// Restrição do perfil (`com.apple.applicationaccess`), aplicada só via mobileconfig.
    case restriction(key: String)
    /// Preferência gravada diretamente (reversível pelo diário).
    case preference(PreferenceTarget, PreferenceValue)
    /// Preferência forçada pelo perfil de configuração.
    case managedPreference(domain: String, key: String, value: PreferenceValue)

    private enum CodingKeys: String, CodingKey { case kind, key, domain, value, scope }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .kind) {
        case "restriction":
            self = .restriction(key: try c.decode(String.self, forKey: .key))
        case "preference":
            let scope = try c.decodeIfPresent(PreferenceScope.self, forKey: .scope) ?? .user
            let target = PreferenceTarget(domain: try c.decode(String.self, forKey: .domain),
                                          key: try c.decode(String.self, forKey: .key), scope: scope)
            self = .preference(target, try c.decode(PreferenceValue.self, forKey: .value))
        case "managedPreference":
            self = .managedPreference(domain: try c.decode(String.self, forKey: .domain),
                                      key: try c.decode(String.self, forKey: .key),
                                      value: try c.decode(PreferenceValue.self, forKey: .value))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "tipo de mudança desconhecido: \(other)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .restriction(let key):
            try c.encode("restriction", forKey: .kind)
            try c.encode(key, forKey: .key)
        case .preference(let t, let v):
            try c.encode("preference", forKey: .kind)
            try c.encode(t.domain, forKey: .domain)
            try c.encode(t.key, forKey: .key)
            try c.encode(t.scope, forKey: .scope)
            try c.encode(v, forKey: .value)
        case .managedPreference(let d, let k, let v):
            try c.encode("managedPreference", forKey: .kind)
            try c.encode(d, forKey: .domain)
            try c.encode(k, forKey: .key)
            try c.encode(v, forKey: .value)
        }
    }

    /// Se a mudança só existe dentro de um perfil de configuração.
    public var needsConfigurationProfile: Bool {
        if case .preference = self { return false }
        return true
    }
}

public struct TweakCategory: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var symbol: String
    public var title: LocalizedText
}

public struct Tweak: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var category: String
    public var title: LocalizedText
    public var summary: LocalizedText
    public var caveat: LocalizedText?
    public var changes: [TweakChange]
    public var restartProcesses: [String]
    public var since: MacOSVersion

    public func isAvailable(on version: MacOSVersion) -> Bool { version >= since }
}

struct TweaksDocument: Codable {
    var schemaVersion: Int
    var categories: [TweakCategory]
    var tweaks: [Tweak]
}
