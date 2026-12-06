import Foundation

/// Identidade centralizada do aplicativo. Trocar nome, bundle ou repositório
/// acontece somente aqui (seção 3 da especificação).
public enum AppIdentity {
    public static let name = "MacVeyra"
    public static let subtitle = "macOS Optimizer & Debloat"
    public static let slogan = "Less overhead. More performance."
    public static let bundleIdentifier = "com.anglersondev.macveyra"
    public static let helperBundleIdentifier = "com.anglersondev.macveyra.helper"
    public static let developer = "Anglerson (Anglersondev)"
    public static let repositoryURL = URL(string: "https://github.com/Anglersondev/MacVeyra")!
    public static let releasesURL = URL(string: "https://github.com/Anglersondev/MacVeyra/releases")!
    public static let version = "0.1.0"
    public static let build = "1"

    /// Prefixo usado em identificadores de perfis mobileconfig gerados pelo app.
    public static let profileIdentifierPrefix = "com.anglersondev.macveyra.profile"

    /// Pasta de dados do app (diário, backups, quarentena, perfis).
    public static func supportDirectory(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(name, isDirectory: true)
    }
}
