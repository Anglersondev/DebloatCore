import Foundation

/// Regras de caminho para limpeza, desinstalação e quarentena (seções 16 e 17).
/// Um caminho só é aceito quando, depois de normalizado e com links simbólicos
/// resolvidos, fica dentro de uma raiz permitida e fora de qualquer área protegida.
public struct PathPolicy: Sendable {
    public var home: String
    /// Raízes onde remoção/quarentena é permitida.
    public var allowedRoots: [String]
    /// Caminhos que nunca são tocados, mesmo dentro de uma raiz permitida.
    public var protectedPaths: [String]
    /// Resolve links simbólicos. Injetável para testes.
    public var resolveSymlinks: @Sendable (String) -> String

    public init(home: String,
                allowedRoots: [String]? = nil,
                protectedPaths: [String]? = nil,
                resolveSymlinks: @escaping @Sendable (String) -> String = { ($0 as NSString).resolvingSymlinksInPath }) {
        let h = (home as NSString).standardizingPath
        self.home = h
        self.allowedRoots = allowedRoots ?? [
            "\(h)/Library/Caches",
            "\(h)/Library/Logs",
            "\(h)/Library/Application Support",
            "\(h)/Library/Preferences",
            "\(h)/Library/Containers",
            "\(h)/Library/Group Containers",
            "\(h)/Library/LaunchAgents",
            "\(h)/Library/Saved Application State",
            "\(h)/Library/HTTPStorages",
            "\(h)/Library/WebKit",
            "\(h)/Library/Developer/Xcode/DerivedData",
            "\(h)/Library/Developer/CoreSimulator/Caches",
            "\(h)/Downloads",
            "\(h)/.npm/_cacache",
            "\(h)/.cache",
            "/Applications",
            "\(h)/Applications",
        ]
        self.protectedPaths = protectedPaths ?? [
            "/", "/System", "/usr", "/bin", "/sbin", "/private", "/Library", "/Applications",
            "/Users", h,
            "\(h)/Library", "\(h)/Library/Keychains", "\(h)/Library/Mail", "\(h)/Library/Messages",
            "\(h)/Library/Mobile Documents", "\(h)/Library/Photos", "\(h)/Library/Safari",
            "\(h)/Library/Cookies", "\(h)/Library/Accounts", "\(h)/Library/Application Support/MobileSync",
            "\(h)/Library/Application Support/com.apple.TCC", "\(h)/Library/Application Support/AddressBook",
            "\(h)/Library/Application Support/CallHistoryDB", "\(h)/Documents", "\(h)/Desktop",
            "\(h)/Pictures", "\(h)/Movies", "\(h)/Music", "\(h)/.ssh", "\(h)/.gnupg",
            "\(h)/Library/Application Support/\(AppIdentity.supportDirectoryName)",
        ]
        self.resolveSymlinks = resolveSymlinks
    }

    /// Valida o item e recusa redirecionamentos no diretório pai.
    public func validateForRemoval(_ raw: String) throws -> String {
        let resolved = try normalize(raw)
        guard isInsideAllowedRoot(resolved) else {
            throw ValidationError.pathRejected(raw, reason: "fora das pastas autorizadas")
        }
        if Self.isAncestor("\(home)/Applications", of: resolved),
           !isInstalledApplicationPath(resolved) {
            throw ValidationError.pathRejected(raw, reason: "apenas apps no nível principal de Aplicativos")
        }
        let comparable = Self.protectionKey(resolved)
        if protectedPaths.contains(where: { Self.protectionKey($0) == comparable }) {
            throw ValidationError.pathRejected(raw, reason: "caminho protegido")
        }
        // Uma área protegida que contém o caminho só é aceitável se houver uma
        // raiz permitida dentro dela (ou igual a ela) que também contenha o caminho.
        // Ex.: ~/Library/Caches/x passa; ~/Library/Application Support/MobileSync/x não.
        for p in protectedPaths.map(Self.protectionKey) where Self.isAncestor(p, of: comparable) {
            let covered = allowedRoots.contains { root in
                let key = Self.protectionKey(root)
                return (key == p || Self.isAncestor(p, of: key)) && Self.isAncestor(root, of: resolved)
            }
            if !covered {
                throw ValidationError.pathRejected(raw, reason: "dentro de área protegida \(p)")
            }
        }
        return resolved
    }

    /// O destino da restauração segue os mesmos limites do caminho original.
    public func validateForRestore(_ raw: String) throws -> String {
        try validateForRemoval(raw)
    }

    func validateForApplicationRemoval(_ raw: String) throws -> String {
        let path = try validateForRemoval(raw)
        guard isInstalledApplicationPath(path) else {
            throw ValidationError.pathRejected(raw, reason: "apenas apps no nível principal de Aplicativos")
        }
        return path
    }

    private func isInstalledApplicationPath(_ path: String) -> Bool {
        let item = path as NSString
        let parent = item.deletingLastPathComponent
        return item.pathExtension.lowercased() == "app"
            && (parent == "/Applications" || parent == "\(home)/Applications")
    }

    func normalize(_ raw: String) throws -> String {
        guard !raw.isEmpty, raw.hasPrefix("/") || raw.hasPrefix("~") else {
            throw ValidationError.pathRejected(raw, reason: "caminho relativo")
        }
        guard !raw.contains("\0"), !raw.unicodeScalars.contains(where: { $0 == "\n" || $0 == "\r" }) else {
            throw ValidationError.pathRejected(raw, reason: "caracteres de controle")
        }
        var p = raw
        if p == "~" { p = home } else if p.hasPrefix("~/") { p = home + p.dropFirst(1) }
        else if p.hasPrefix("~") { throw ValidationError.pathRejected(raw, reason: "home de outro usuário") }
        guard !p.split(separator: "/").contains("..") else {
            throw ValidationError.pathRejected(raw, reason: "segmento ..")
        }
        p = Self.lexicallyNormalized(p)
        guard p != "/" else { return p }
        // Resolve links do diretório pai: o item final pode ser um link, e nesse
        // caso remove-se o link, não o destino.
        let parent = (p as NSString).deletingLastPathComponent
        let name = (p as NSString).lastPathComponent
        let resolvedParent = Self.lexicallyNormalized(resolveSymlinks(parent))
        guard resolvedParent == parent else {
            throw ValidationError.pathRejected(raw, reason: "diretório pai redirecionado")
        }
        return resolvedParent == "/" ? "/" + name : resolvedParent + "/" + name
    }

    static func lexicallyNormalized(_ path: String) -> String {
        var out: [Substring] = []
        for comp in path.split(separator: "/", omittingEmptySubsequences: true) {
            if comp == "." { continue }
            if comp == ".." { if !out.isEmpty { out.removeLast() }; continue }
            out.append(comp)
        }
        return "/" + out.joined(separator: "/")
    }

    static func isAncestor(_ a: String, of b: String) -> Bool {
        if a == "/" { return b != "/" }
        return b.hasPrefix(a + "/")
    }

    private static func protectionKey(_ path: String) -> String {
        path.precomposedStringWithCanonicalMapping.lowercased()
    }

    func isInsideAllowedRoot(_ p: String) -> Bool {
        allowedRoots.contains { Self.isAncestor($0, of: p) }
    }
}
