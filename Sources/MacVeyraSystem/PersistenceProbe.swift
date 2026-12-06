import CoreFoundation
import Foundation
import MacVeyraCore
import Security

public struct LaunchdItem: Identifiable, Sendable {
    public let path: String
    public let domain: LaunchdDomainKind
    public let usesSystemDirectory: Bool
    public let manifest: LaunchdManifest
    public var id: String { path }
}

public struct PersistenceReport: Sendable {
    public let items: [LaunchdItem]
    public let directoriesRead: Int
    public let directoriesUnavailable: Int
}

/// Inventário de plists acessíveis. A lista representa arquivos presentes no disco.
public enum PersistenceProbe {
    public static func inventory() -> PersistenceReport {
        let userAgents = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents").path
        let locations = LaunchdProbe.daemonDirectories.map { ($0, LaunchdDomainKind.system) }
            + (LaunchdProbe.agentDirectories + [userAgents]).map { ($0, LaunchdDomainKind.user) }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        var items: [LaunchdItem] = []
        var located = 0
        var inaccessible = 0
        for (directory, domain) in locations {
            let paths: [URL]
            do {
                paths = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: directory),
                            includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
                located += 1
            } catch {
                let cocoa = error as NSError
                if cocoa.domain != NSCocoaErrorDomain || cocoa.code != NSFileReadNoSuchFileError {
                    inaccessible += 1
                }
                continue
            }
            for path in paths where path.pathExtension == "plist" {
                guard let info = try? path.resourceValues(forKeys: keys), info.isRegularFile == true, info.isSymbolicLink != true,
                      let size = info.fileSize, size <= 262_144, let data = try? Data(contentsOf: path),
                      let manifest = LaunchdManifest.parse(data) else { continue }
                let system = directory.hasPrefix("/System/") || directory.hasPrefix("/Library/Apple/System/")
                items.append(LaunchdItem(path: path.path, domain: domain, usesSystemDirectory: system, manifest: manifest))
            }
        }
        return PersistenceReport(items: items.sorted { ($0.manifest.label, $0.path) < ($1.manifest.label, $1.path) },
                                 directoriesRead: located, directoriesUnavailable: inaccessible)
    }
}

public struct CodeSignatureStatus: Sendable {
    public enum State: Sendable { case valid, unsigned, invalid, unavailable }

    public let state: State
    public let signer: String?
    public let teamIdentifier: String?
}

public enum CodeSignatureProbe {
    public static func read(executablePath: String) -> CodeSignatureStatus {
        var code: SecStaticCode?
        let url = URL(fileURLWithPath: executablePath) as CFURL
        let built = SecStaticCodeCreateWithPath(url, [], &code)
        guard built == errSecSuccess, let code else {
            return CodeSignatureStatus(state: built == errSecCSUnsigned ? .unsigned : .unavailable,
                                       signer: nil, teamIdentifier: nil)
        }
        switch SecStaticCodeCheckValidity(code, [], nil) {
        case errSecSuccess:
            var info: CFDictionary?
            _ = SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
            let metadata = info as? [String: Any]
            let certificates = metadata?[kSecCodeInfoCertificates as String] as? [SecCertificate]
            let signer = certificates?.first.flatMap(SecCertificateCopySubjectSummary).map { $0 as String }
            return CodeSignatureStatus(state: .valid, signer: signer,
                                       teamIdentifier: metadata?[kSecCodeInfoTeamIdentifier as String] as? String)
        case errSecCSUnsigned:
            return CodeSignatureStatus(state: .unsigned, signer: nil, teamIdentifier: nil)
        case errSecCSSignatureFailed, errSecCSBadResource:
            return CodeSignatureStatus(state: .invalid, signer: nil, teamIdentifier: nil)
        default:
            return CodeSignatureStatus(state: .unavailable, signer: nil, teamIdentifier: nil)
        }
    }
}
