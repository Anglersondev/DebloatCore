import AppKit
import Foundation
import MacVeyraCore

/// Apoio ao desinstalador: arquivos do app, encerramento e posse de apps instalados pelo sistema.
public enum AppRemovalSupport {
    public struct Leftover: Sendable, Hashable {
        public var path: String
        public var bytes: Int64
        /// Encontrado só pelo nome do app (sem o identificador). Fica desmarcado por padrão,
        /// porque outra ferramenta pode usar uma pasta com o mesmo nome.
        public var byNameOnly: Bool
    }

    /// Arquivos do app nas pastas da conta do usuário. Pelo identificador exato e, à parte,
    /// pastas com exatamente o nome do app em Application Support, Caches e Logs.
    public static func leftovers(bundleID: String, appName: String? = nil, home: String = NSHomeDirectory()) -> [Leftover] {
        guard OperationValidator.isValidPreferenceDomain(bundleID), !bundleID.hasPrefix("."),
              bundleID != "NSGlobalDomain", bundleID.contains(".") else { return [] }
        let lib = home + "/Library/"
        var candidates: [(String, Bool)] = [
            "Caches/\(bundleID)", "Logs/\(bundleID)", "Preferences/\(bundleID).plist",
            "Application Support/\(bundleID)", "Containers/\(bundleID)", "Saved Application State/\(bundleID).savedState",
            "HTTPStorages/\(bundleID)", "HTTPStorages/\(bundleID).binarycookies", "WebKit/\(bundleID)",
        ].map { (lib + $0, false) }
        if let name = appName?.trimmingCharacters(in: .whitespaces), name.count >= 3, !name.contains("/"),
           !name.hasPrefix("."), name.lowercased() != "apple" {
            for folder in ["Application Support", "Caches", "Logs"] {
                let dir = lib + folder
                for entry in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
                where entry.caseInsensitiveCompare(name) == .orderedSame {
                    candidates.append((dir + "/" + entry, true))
                }
            }
        }
        var out: [Leftover] = []
        var seen = Set<String>()
        for (path, byName) in candidates where seen.insert(path).inserted {
            var info = stat()
            guard lstat(path, &info) == 0, info.st_uid == geteuid() else { continue }
            out.append(Leftover(path: path, bytes: CacheCleaner.allocatedSize(path), byNameOnly: byName))
        }
        return out
    }

    /// `true` se o pacote do app pertence a outra conta (normalmente root, em apps da App Store
    /// ou instalados por pacote). Nesse caso o macOS pede autorização para mudar o dono.
    public static func needsOwnership(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && info.st_uid != geteuid()
    }

    /// Pede autorização ao macOS (janela do sistema; o DebloatCore nunca vê a senha) e passa
    /// o pacote do app para a conta do usuário, para que ele possa ir para a quarentena.
    public static func takeOwnership(of path: String) async throws {
        let policy = PathPolicy(home: NSHomeDirectory())
        let checked = try policy.validateForRemoval(path)
        guard (checked as NSString).pathExtension == "app" else { throw CocoaError(.fileWriteNoPermission) }
        let auth = try await NSWorkspace.shared.requestAuthorization(to: .setAttributes)
        let fm = FileManager(authorization: auth)
        try fm.setAttributes([.ownerAccountID: NSNumber(value: getuid())], ofItemAtPath: checked)
    }

    /// Pede ao app para sair e espera até `timeout`. Não força o encerramento.
    public static func quit(bundleID: String, timeout: TimeInterval = 15) async -> Bool {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        apps.forEach { $0.terminate() }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).allSatisfy(\.isTerminated) { return true }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        return false
    }
}

/// Processos que precisam reiniciar para um ajuste de preferência aparecer.
public enum SettingsRelauncher {
    static let byDomain: [String: String] = [
        "com.apple.dock": "Dock",
        "com.apple.WindowManager": "Dock",
        "com.apple.finder": "Finder",
        "com.apple.screencapture": "SystemUIServer",
    ]

    public static func processes(for operations: [SystemOperation]) -> Set<String> {
        Set(operations.compactMap { op in
            if case .setPreference(let t, _) = op { return byDomain[t.domain] }
            return nil
        })
    }

    /// Equivale a `killall`: o macOS abre o processo de novo na hora. Só processos da conta do usuário.
    public static func relaunch(_ names: Set<String>) {
        let uid = getuid()
        for pid in ProcessProbe.allPIDs() {
            guard let path = ProcessProbe.executablePath(pid: pid),
                  names.contains((path as NSString).lastPathComponent),
                  path.hasPrefix("/System/Library/CoreServices/") else { continue }
            var info = proc_bsdinfo()
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0,
                  info.pbi_uid == uid else { continue }
            kill(pid, SIGTERM)
        }
    }
}
