import Foundation

/// Identidade pública e identificadores persistentes do aplicativo.
public enum AppIdentity {
    public static let name = "DebloatCore"
    public static let subtitle = "macOS Debloat & Apple Intelligence Controls"
    public static let slogan = "Take control of your Mac."

    // Keep these values stable so existing installations retain their state.
    public static let supportDirectoryName = "MacVeyra"
    public static let bundleIdentifier = "com.anglersondev.macveyra"
    public static let helperBundleIdentifier = "com.anglersondev.macveyra.helper"
    public static let developer = "Anglerson (Anglersondev)"
    public static let repositoryURL = URL(string: "https://github.com/Anglersondev/DebloatCore")!
    public static let releasesURL = repositoryURL.appendingPathComponent("releases")
    public static let donationURL = URL(string: "https://pixgg.com/Anglerson")!
    public static let version = "1.0.0"
    public static let build = "1"
    // Keep the GitHub update sequence increasing so builds 8 and 9 can detect this release.
    public static let updateSequence = 10
    public static var releaseTag: String { "v\(displayVersion)-build\(updateSequence)" }
    public static var displayVersion: String { MacOSVersion(string: version)?.description ?? version }

    /// Prefixo usado em identificadores de perfis mobileconfig gerados pelo app.
    public static let profileIdentifierPrefix = "com.anglersondev.macveyra.profile"

    /// Pasta de dados do app (diário, backups, quarentena, perfis).
    public static func supportDirectory(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(supportDirectoryName, isDirectory: true)
    }
}
