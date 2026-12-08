import Foundation
import MacVeyraCore

/// Pacotes instalados por .pkg e pelo Homebrew (ideias do Pearcleaner, Apache + Commons Clause; implementação própria).
public enum PackageInventory {
    public struct Receipt: Identifiable, Hashable, Sendable {
        public var id: String
        public var version: String
        public var installed: Date?
        /// Pasta onde o pacote instalou (volume + location).
        public var location: String
        public var fileCount: Int
        /// O instalador colocou um app e ele não existe mais: o recibo e o que sobrou são sobras.
        public var appMissing: Bool
        public var forgetCommand: String { "sudo pkgutil --forget \(id)" }
    }

    /// Recibos de terceiros (`pkgutil`). Só leitura: esquecer um recibo exige senha.
    public static func receipts() -> [Receipt] {
        guard let out = try? ProcessRunner.run("/usr/sbin/pkgutil", ["--pkgs"], timeout: 20), out.status == 0 else { return [] }
        let ids = out.stdout.split(separator: "\n").map(String.init).filter { !$0.hasPrefix("com.apple.") && OperationValidator.isValidLabel($0) }
        return ids.compactMap { id -> Receipt? in
            guard let info = try? ProcessRunner.run("/usr/sbin/pkgutil", ["--pkg-info", id], timeout: 10), info.status == 0 else { return nil }
            var fields: [String: String] = [:]
            for line in info.stdout.split(separator: "\n") {
                let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                if parts.count == 2 { fields[parts[0]] = parts[1] }
            }
            let base = ((fields["volume"] ?? "/") as NSString).appendingPathComponent(fields["location"] ?? "")
            let files = (try? ProcessRunner.run("/usr/sbin/pkgutil", ["--files", id], timeout: 20))?.stdout
                .split(separator: "\n").map(String.init) ?? []
            // Apps de primeiro nível no recibo (ex.: "CotEditor.app").
            let apps = files.filter { $0.hasSuffix(".app") && !$0.contains("/") }
            let missing = !apps.isEmpty && apps.allSatisfy { !FileManager.default.fileExists(atPath: (base as NSString).appendingPathComponent($0)) }
            return Receipt(id: id, version: fields["version"] ?? "?",
                           installed: fields["install-time"].flatMap(TimeInterval.init).map(Date.init(timeIntervalSince1970:)),
                           location: base, fileCount: files.count, appMissing: missing)
        }.sorted { ($0.appMissing ? 0 : 1, $0.id) < ($1.appMissing ? 0 : 1, $1.id) }
    }

    public struct BrewPackage: Identifiable, Hashable, Sendable {
        public var id: String { (isCask ? "cask:" : "formula:") + name }
        public var name: String
        public var isCask: Bool
        public var versions: [String]
        public var bytes: Int64
        /// Versões antigas que o `brew cleanup` apagaria.
        public var oldVersionsBytes: Int64
    }

    public static var brewPath: String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Lê o Cellar e o Caskroom direto do disco (sem rodar o brew).
    public static func brewPackages() -> [BrewPackage] {
        guard let brew = brewPath else { return [] }
        let prefix = ((brew as NSString).deletingLastPathComponent as NSString).deletingLastPathComponent
        var out: [BrewPackage] = []
        for (dir, cask) in [(prefix + "/Cellar", false), (prefix + "/Caskroom", true)] {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where !name.hasPrefix(".") {
                let path = dir + "/" + name
                let versions = ((try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []).filter { !$0.hasPrefix(".") }.sorted {
                    $0.compare($1, options: .numeric) == .orderedAscending
                }
                let sizes = versions.map { CacheCleaner.allocatedSize(path + "/" + $0) }
                out.append(BrewPackage(name: name, isCask: cask, versions: versions, bytes: sizes.reduce(0, +),
                                       oldVersionsBytes: cask ? 0 : sizes.dropLast().reduce(0, +)))
            }
        }
        return out.sorted { $0.bytes > $1.bytes }
    }

    /// `brew cleanup`: apaga versões antigas e downloads guardados. Roda como o próprio usuário.
    public static func brewCleanup() throws -> String {
        guard let brew = brewPath else { throw BackendError.notFound("Homebrew") }
        let out = try ProcessRunner.run(brew, ["cleanup"], timeout: 600)
        guard out.status == 0 else { throw BackendError.commandFailed(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return out.stdout.split(separator: "\n").last.map(String.init) ?? ""
    }

    /// `brew uninstall <nome>`; o próprio Homebrew recusa se outro pacote depender dele.
    public static func brewUninstall(_ p: BrewPackage) throws {
        guard let brew = brewPath else { throw BackendError.notFound("Homebrew") }
        guard OperationValidator.isValidLabel(p.name.replacingOccurrences(of: "@", with: "-").replacingOccurrences(of: "+", with: "-")) else {
            throw BackendError.unsupported("nome inválido")
        }
        let out = try ProcessRunner.run(brew, p.isCask ? ["uninstall", "--cask", p.name] : ["uninstall", p.name], timeout: 600)
        guard out.status == 0 else { throw BackendError.commandFailed(out.stderr.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
}
