import AppKit
import CryptoKit
import Foundation
import MacVeyraCore

/// Arquivos grandes, duplicados e sobras de apps removidos (ideias do PureMac, MIT, e do Pearcleaner,
/// Apache + Commons Clause; implementação própria). Nada é selecionado ou apagado sozinho: arquivos pessoais
/// vão para a Lixeira e sobras de apps para a quarentena do DebloatCore, ambas recuperáveis.
public enum FileFinder {
    public struct File: Identifiable, Hashable, Sendable {
        public var id: String { path }
        public var path: String
        public var bytes: Int64
        public var modified: Date?
    }

    public struct DuplicateSet: Identifiable, Hashable, Sendable {
        public var id: String { hash }
        public var hash: String
        public var files: [File]
        /// Espaço que volta apagando todas as cópias menos uma.
        public var wasted: Int64 { files.dropFirst().reduce(0) { $0 + $1.bytes } }
    }

    public struct ScanResult: Sendable {
        public var large: [File]
        public var duplicates: [DuplicateSet]
    }

    public static func defaultFolders(home: String = NSHomeDirectory()) -> [String] {
        ["Downloads", "Desktop", "Documents", "Movies", "Music", "Pictures"].map { home + "/" + $0 }
    }

    /// Só existe na nuvem (iCloud, Google Drive, Dropbox…): não ocupa o disco, abrir baixa o arquivo
    /// e apagar tira a cópia da nuvem.
    static func isCloudOnly(_ info: stat) -> Bool {
        info.st_flags & UInt32(SF_DATALESS) != 0
    }

    /// Percorre as pastas sem entrar em pacotes (.app, .photoslibrary…), sem seguir links
    /// e sem tocar em arquivos que só existem na nuvem.
    private static func walk(_ folders: [String], isCancelled: () -> Bool, _ body: (File, Int64) -> Void) {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
                                        .totalFileAllocatedSizeKey, .contentModificationDateKey]
        for folder in folders {
            let root = URL(fileURLWithPath: folder)
            guard !isCancelled(),
                  (try? root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
                  let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys),
                                                         options: [.skipsPackageDescendants, .skipsHiddenFiles],
                                                         errorHandler: { _, _ in true }) else { continue }
            for case let url as URL in e {
                if isCancelled() { return }
                guard let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true, v.isSymbolicLink != true,
                      let logical = v.fileSize, let allocated = v.totalFileAllocatedSize else { continue }
                var info = stat()
                guard lstat(url.path, &info) == 0, !isCloudOnly(info) else { continue }
                body(File(path: url.path, bytes: Int64(allocated), modified: v.contentModificationDate), Int64(logical))
            }
        }
    }

    public static func scan(in folders: [String] = defaultFolders(), minLargeBytes: Int64 = 500_000_000,
                            minDuplicateBytes: Int64 = 10_000_000, largeLimit: Int = 200,
                            isCancelled: () -> Bool = { false }, willCompareContents: () -> Void = {}) -> ScanResult {
        search(in: folders, minLargeBytes: minLargeBytes, minDuplicateBytes: minDuplicateBytes,
               largeLimit: largeLimit, isCancelled: isCancelled, willCompareContents: willCompareContents)
    }

    public static func largeFiles(in folders: [String] = defaultFolders(), minBytes: Int64 = 500_000_000,
                                  limit: Int = 200, isCancelled: () -> Bool = { false }) -> [File] {
        search(in: folders, minLargeBytes: minBytes, minDuplicateBytes: nil,
               largeLimit: limit, isCancelled: isCancelled).large
    }

    public static func duplicates(in folders: [String] = defaultFolders(), minBytes: Int64 = 10_000_000,
                                  isCancelled: () -> Bool = { false }) -> [DuplicateSet] {
        search(in: folders, minLargeBytes: nil, minDuplicateBytes: minBytes,
               largeLimit: 0, isCancelled: isCancelled).duplicates
    }

    private static func search(in folders: [String], minLargeBytes: Int64?, minDuplicateBytes: Int64?, largeLimit: Int,
                               isCancelled: () -> Bool, willCompareContents: () -> Void = {}) -> ScanResult {
        var large: [File] = []
        var bySize: [Int64: [File]] = [:]
        walk(folders, isCancelled: isCancelled) { file, logicalBytes in
            if let minLargeBytes, file.bytes >= minLargeBytes { large.append(file) }
            if let minDuplicateBytes, logicalBytes >= minDuplicateBytes { bySize[logicalBytes, default: []].append(file) }
        }
        large.sort { ($0.bytes, $0.path) > ($1.bytes, $1.path) }
        var sets: [DuplicateSet] = []
        if bySize.values.contains(where: { $0.count > 1 }), !isCancelled() { willCompareContents() }
        for (size, files) in bySize where files.count > 1 {
            if isCancelled() { break }
            var byHash: [String: [File]] = [:]
            var checked = Set<FileIdentity>()
            // Stable order also decides which path represents multiple links to one inode.
            for file in files.sorted(by: { $0.path < $1.path }) {
                if let hash = digest(file.path, size: size, checked: &checked, isCancelled: isCancelled) {
                    byHash[hash, default: []].append(file)
                }
            }
            for (h, group) in byHash where group.count > 1 {
                let ordered = group.sorted { ($0.modified ?? .distantPast, $0.path) < ($1.modified ?? .distantPast, $1.path) }
                sets.append(DuplicateSet(hash: h, files: ordered))
            }
        }
        sets.sort { ($0.wasted, $0.hash) > ($1.wasted, $1.hash) }
        return ScanResult(large: Array(large.prefix(max(0, largeLimit))), duplicates: sets)
    }

    private struct FileIdentity: Hashable {
        let device: dev_t
        let inode: ino_t
    }

    private static func digest(_ path: String, size: Int64, checked: inout Set<FileIdentity>,
                               isCancelled: () -> Bool) -> String? {
        // Conferido de novo: o macOS pode ter mandado o arquivo para a nuvem depois da varredura.
        var current = stat()
        guard !isCancelled(), lstat(path, &current) == 0, !isCloudOnly(current) else { return nil }
        let descriptor = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor != -1 else { return nil }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var before = stat()
        guard fstat(descriptor, &before) == 0, before.st_mode & S_IFMT == S_IFREG, before.st_size == size else { return nil }
        let identity = FileIdentity(device: before.st_dev, inode: before.st_ino)
        guard !checked.contains(identity) else { return nil }
        var hasher = SHA256()
        var remaining = size
        while remaining > 0 {
            guard !isCancelled(), let chunk = try? handle.read(upToCount: Int(min(4 << 20, remaining))),
                  !chunk.isEmpty else { return nil }
            hasher.update(data: chunk)
            remaining -= Int64(chunk.count)
        }
        var after = stat()
        guard fstat(descriptor, &after) == 0, after.st_size == size,
              before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec,
              before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec,
              before.st_ctimespec.tv_sec == after.st_ctimespec.tv_sec,
              before.st_ctimespec.tv_nsec == after.st_ctimespec.tv_nsec else { return nil }
        checked.insert(identity)
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Tira da seleção as cópias que deixariam um grupo sem nenhum arquivo. O sobrevivente é conferido
    /// no disco: a cópia não marcada pode ter sido apagada ou mudada depois da busca.
    public static func keepingOneCopy(_ selected: Set<String>, groups: [[String]]) -> [String] {
        var allowed = selected
        for group in groups {
            let chosen = group.filter(selected.contains)
            guard !chosen.isEmpty else { continue }
            let sizes = Set(chosen.compactMap(regularFileSize))
            let survivor = group.contains { path in
                !selected.contains(path) && regularFileSize(path).map(sizes.contains) == true
            }
            if !survivor { allowed.subtract(chosen) }
        }
        return allowed.sorted()
    }

    private static func regularFileSize(_ path: String) -> Int64? {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
        return Int64(info.st_size)
    }

    /// Manda para a Lixeira (recuperável pelo Finder). Só arquivos da conta do usuário dentro da pasta pessoal.
    public static func moveToTrash(_ paths: [String], home: String = NSHomeDirectory()) -> (moved: Int64, failed: [String]) {
        var moved: Int64 = 0
        var failed: [String] = []
        let root = URL(fileURLWithPath: home).standardizedFileURL
        let canonicalHome = root.resolvingSymlinksInPath().path
        for path in paths {
            let original = URL(fileURLWithPath: path).standardizedFileURL.path
            guard original.hasPrefix(root.path + "/") else { failed.append(path); continue }
            let resolved = canonicalHome + original.dropFirst(root.path.count)
            var info = stat()
            let url = URL(fileURLWithPath: resolved)
            guard !resolved.lowercased().hasPrefix(canonicalHome.lowercased() + "/library/"),
                  url.resolvingSymlinksInPath().path == resolved, lstat(resolved, &info) == 0,
                  info.st_mode & S_IFMT == S_IFREG, info.st_uid == geteuid(),
                  !isCloudOnly(info) else { failed.append(path); continue }
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                if info.st_nlink == 1 { moved += Int64(info.st_blocks) * 512 }
            } catch {
                failed.append(path)
            }
        }
        return (moved, failed)
    }
}

/// Pastas e preferências deixadas por apps que não estão mais instalados.
public enum OrphanFinder {
    public struct Orphan: Identifiable, Hashable, Sendable {
        public var id: String { path }
        public var bundleID: String
        public var path: String
        public var bytes: Int64
    }

    static let locations = ["Application Support", "Caches", "Containers", "Preferences", "Saved Application State",
                            "HTTPStorages", "WebKit", "Logs"]

    /// Gerenciadores de senhas nunca entram como sobra: a pasta pode ser a única cópia do cofre.
    static let passwordManagers = ["com.1password.", "com.agilebits.", "com.bitwarden.", "org.keepassxc.", "com.lastpass.", "com.dashlane.",
                                   "com.markmcguill.strongbox", "com.strongbox", "me.proton.pass", "ch.protonmail.pass", "in.sinew.enpass",
                                   "pw.buttercup.", "com.nordpass.", "com.nordsec.nordpass", "com.keepersecurity.", "com.callpod.keeper"]

    static func isPasswordManager(_ id: String) -> Bool {
        let lower = id.lowercased()
        return passwordManagers.contains { lower.hasPrefix($0) || lower.contains("." + $0) }
    }

    /// Nome no formato de identificador (com.empresa.app), ignorando os da Apple.
    static func bundleID(fromItemName name: String) -> String? {
        var id = name
        for ext in [".plist", ".savedState", ".binarycookies"] where id.hasSuffix(ext) { id = String(id.dropLast(ext.count)) }
        let parts = id.split(separator: ".")
        guard parts.count >= 3, !parts.contains("apple"), !id.hasPrefix("group."), !id.hasPrefix("systemgroup."),
              !id.hasPrefix("org.swift."), !isPasswordManager(id),
              OperationValidator.isValidLabel(id), parts.allSatisfy({ !$0.isEmpty }) else { return nil }
        return id
    }

    /// `known` devolve se há um app com o identificador (instalado ou aberto).
    public static func scan(home: String = NSHomeDirectory(), known: ((String) -> Bool)? = nil) -> [Orphan] {
        // Lista refeita a cada busca: um app removido há pouco já conta como removido.
        let apps = known == nil ? knownApps() : []
        let isKnown = known ?? { Self.isKnown($0, apps: apps) }
        var out: [Orphan] = []
        for loc in locations {
            let dir = home + "/Library/" + loc
            for name in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] {
                guard let id = bundleID(fromItemName: name), !isKnown(id) else { continue }
                let path = dir + "/" + name
                out.append(Orphan(bundleID: id, path: path, bytes: CacheCleaner.allocatedSize(path)))
            }
        }
        return out.sorted { ($0.bundleID, $0.path) < ($1.bundleID, $1.path) }
    }

    /// Comandos do Terminal que apontam para dentro de um app que não existe mais (ideia do Mole, refeita).
    /// Só leitura: eles costumam ser do Homebrew ou do instalador do app.
    public static func brokenCommandLinks(in directories: [String] = ["/usr/local/bin", "/opt/homebrew/bin",
                                                                      NSHomeDirectory() + "/.local/bin", NSHomeDirectory() + "/bin"]) -> [String] {
        let fm = FileManager.default
        return directories.flatMap { dir in
            ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).map { dir + "/" + $0 }
        }.filter { path in
            guard let target = try? fm.destinationOfSymbolicLink(atPath: path), let end = target.range(of: ".app/") else { return false }
            let app = String(target[..<end.lowerBound]) + ".app"
            // Um app em outro volume pode só estar desmontado.
            return app.hasPrefix("/") && !app.hasPrefix("/Volumes/") && !fm.fileExists(atPath: app)
        }.sorted()
    }

    /// Identificadores dos apps abertos e dos instalados em Aplicativos.
    private static func knownApps() -> Set<String> {
        var ids = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
        for dir in ["/Applications", "/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
            for app in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where app.hasSuffix(".app") {
                if let id = Bundle(path: dir + "/" + app)?.bundleIdentifier { ids.insert(id.lowercased()) }
            }
        }
        return ids
    }

    /// Um identificador é conhecido se um app com ele (ou com um prefixo dele, para auxiliares
    /// como com.empresa.app.helper) existe ou está aberto, ou se pertence ao próprio DebloatCore.
    private static func isKnown(_ id: String, apps: Set<String>) -> Bool {
        let lower = id.lowercased()
        if lower.hasPrefix(AppIdentity.bundleIdentifier.lowercased()) { return true }
        if NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil { return true }
        return apps.contains { lower == $0 || lower.hasPrefix($0 + ".") || $0.hasPrefix(lower + ".") }
    }
}
