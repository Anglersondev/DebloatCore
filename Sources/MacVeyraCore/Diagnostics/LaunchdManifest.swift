import Foundation

/// Metadados declarados em um plist no disco.
public struct LaunchdManifest: Equatable, Sendable {
    public enum KeepAlive: String, Equatable, Sendable { case always, conditional, absent }

    public let label: String
    public let executable: String?
    public let runAtLoad: Bool
    public let keepAlive: KeepAlive
    /// Chave `Disabled` do plist: estado padrão quando o launchd não tem override.
    public let disabledByDefault: Bool

    public static func parse(_ data: Data) -> Self? {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let label = root["Label"] as? String, OperationValidator.isValidLabel(label) else { return nil }
        let program: String?
        if let declared = root["Program"] as? String {
            program = declared
        } else {
            program = (root["ProgramArguments"] as? [String])?.first
        }
        let executable = program.flatMap { path in
            path.hasPrefix("/") && !path.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
                ? path : nil
        }
        let keepAlive: KeepAlive
        if root["KeepAlive"] as? Bool == true { keepAlive = .always }
        else if root["KeepAlive"] is [String: Any] { keepAlive = .conditional }
        else { keepAlive = .absent }
        return LaunchdManifest(label: label, executable: executable,
                               runAtLoad: root["RunAtLoad"] as? Bool == true, keepAlive: keepAlive,
                               disabledByDefault: root["Disabled"] as? Bool == true)
    }
}

/// Estado efetivo de um serviço launchd.
public enum LaunchdServiceState {
    /// O override de `launchctl print-disabled` vale primeiro. Sem override, vale a
    /// chave `Disabled` dos plists que declaram o rótulo. Se os plists divergem ou
    /// nenhum declara o rótulo, o estado é desconhecido (`nil`).
    public static func effectiveDisabled(override: Bool?, declaredDefaults: Set<Bool>) -> Bool? {
        if let override { return override }
        guard declaredDefaults.count == 1 else { return nil }
        return declaredDefaults.first
    }
}
