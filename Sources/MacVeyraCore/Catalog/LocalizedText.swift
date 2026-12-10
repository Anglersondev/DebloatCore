import Foundation

public enum InterfaceLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case brazilianPortuguese = "pt-BR"

    public static let preferenceKey = "interfaceLanguage"

    /// Idioma do sistema: português quando o macOS está em português, inglês nos demais casos.
    public static var system: InterfaceLanguage {
        Locale.preferredLanguages.first?.lowercased().hasPrefix("pt") == true ? .brazilianPortuguese : .english
    }

    public var title: String {
        switch self {
        case .english: return "English"
        case .brazilianPortuguese: return "Português (Brasil)"
        }
    }
}

/// Texto em português brasileiro e inglês.
public struct LocalizedText: Codable, Hashable, Sendable {
    public var ptBR: String
    public var en: String

    public init(ptBR: String, en: String) {
        self.ptBR = ptBR
        self.en = en
    }

    private enum CodingKeys: String, CodingKey {
        case ptBR = "pt-BR"
        case en
    }

    /// Escolhe o idioma pela preferência do sistema (pt* → português, resto → inglês).
    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        if let first = preferredLanguages.first, first.lowercased().hasPrefix("pt") { return ptBR }
        return en
    }

    public var localized: String {
        let selection = UserDefaults.standard.string(forKey: InterfaceLanguage.preferenceKey)
        if let selection, let language = InterfaceLanguage(rawValue: selection) {
            return resolved(preferredLanguages: [language.rawValue])
        }
        return resolved()
    }
}
