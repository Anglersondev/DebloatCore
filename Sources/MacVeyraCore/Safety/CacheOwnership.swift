import Foundation

/// App aberto, visto pela limpeza: identificador e nome que aparece no Dock.
public struct OpenApp: Hashable, Sendable {
    public var bundleID: String
    public var name: String?

    public init(bundleID: String, name: String? = nil) {
        self.bundleID = bundleID
        self.name = name
    }
}

/// Descobre se uma pasta de `~/Library/Caches` pertence a um app aberto. Muitos apps não usam o próprio
/// identificador: o Chrome grava em `Google`, o Firefox em `Firefox` e os atualizadores em `nome-updater`.
/// Na dúvida a resposta é "em uso": deixar um cache no lugar não causa perda, apagar o de um app aberto pode causar.
public enum CacheOwnership {
    /// Pastas com nome de fabricante que não aparece no identificador do app.
    private static let vendorFolders: [String: [String]] = [
        "bravesoftware": ["com.brave."],
        "arc": ["company.thebrowser."],
    ]

    /// Partes do identificador que não dizem de quem é o app.
    private static let genericParts: Set<String> = [
        "com", "org", "net", "io", "app", "apps", "co", "dev", "ai", "br", "desktop", "client", "mac", "macos", "osx",
        "browser", "helper", "company", "www",
    ]

    private static let updaterSuffixes = [".shipit", "-updater", ".updater"]

    public static func isInUse(folder: String, by apps: Set<OpenApp>) -> Bool {
        var name = folder.lowercased()
        for suffix in updaterSuffixes where name.hasSuffix(suffix) && name.count > suffix.count {
            name = String(name.dropLast(suffix.count))
        }
        return apps.contains { owns($0, folder: name) }
    }

    private static func owns(_ app: OpenApp, folder: String) -> Bool {
        let id = app.bundleID.lowercased()
        // O próprio identificador ou um auxiliar dele (com.empresa.app.helper).
        if folder == id || folder.hasPrefix(id + ".") { return true }
        if vendorFolders[folder]?.contains(where: id.hasPrefix) == true { return true }
        // Fabricante ou nome do app dentro do identificador: com.google.Chrome usa "Google".
        let parts = id.split(separator: ".").map(String.init)
        if parts.contains(where: { $0 == folder && !genericParts.contains($0) }) { return true }
        // Nome do app: "Microsoft Edge", ou "Firefox" para "Firefox Developer Edition".
        guard let appName = app.name?.lowercased(), !appName.isEmpty else { return false }
        return folder == appName || appName.hasPrefix(folder + " ")
    }
}
