import Foundation
import MacVeyraCore

/// Leitura de serviços launchd sem privilégios.
public enum LaunchdProbe {
    public static let daemonDirectories = [
        "/System/Library/LaunchDaemons",
        "/System/Cryptexes/App/System/Library/LaunchDaemons",
        "/Library/Apple/System/Library/LaunchDaemons",
        "/Library/LaunchDaemons",
    ]
    public static let agentDirectories = [
        "/System/Library/LaunchAgents",
        "/System/Cryptexes/App/System/Library/LaunchAgents",
        "/Library/Apple/System/Library/LaunchAgents",
        "/Library/LaunchAgents",
    ]

    /// Rótulos definidos em cada domínio, lidos dos plists (o nome do arquivo
    /// nem sempre é o rótulo, então o campo `Label` é lido).
    public static func definedLabels() -> [LaunchdDomainKind: Set<String>] {
        func scan(_ dirs: [String]) -> Set<String> {
            var out = Set<String>()
            for dir in dirs {
                guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir) else { continue }
                for f in files where f.hasSuffix(".plist") {
                    let path = (dir as NSString).appendingPathComponent(f)
                    let url = URL(fileURLWithPath: path)
                    if let data = try? Data(contentsOf: url),
                       let d = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
                       let label = d["Label"] as? String, OperationValidator.isValidLabel(label) {
                        out.insert(label)
                    }
                }
            }
            return out
        }
        let userAgents = (NSHomeDirectory() as NSString).appendingPathComponent("Library/LaunchAgents")
        return [.system: scan(daemonDirectories), .user: scan(agentDirectories + [userAgents])]
    }

    /// Saída de `launchctl print-disabled <domínio>`: rótulo → desativado.
    public static func disabledMap(domain: LaunchdDomainKind) -> [String: Bool]? {
        let d = domain.launchctlDomain(uid: getuid())
        guard let out = try? ProcessRunner.run("/bin/launchctl", ["print-disabled", d]), out.status == 0,
              out.stdout.contains("disabled services = {") else { return nil }
        return parseDisabled(out.stdout)
    }

    /// Aceita os dois formatos já usados pelo launchctl:
    /// `"label" => true|false` e `"label" => disabled|enabled`.
    public static func parseDisabled(_ text: String) -> [String: Bool] {
        var map: [String: Bool] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.components(separatedBy: "=>")
            guard parts.count == 2 else { continue }
            let label = parts[0].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let value = parts[1].trimmingCharacters(in: .whitespaces).lowercased()
            guard OperationValidator.isValidLabel(label) else { continue }
            switch value {
            case "true", "disabled": map[label] = true
            case "false", "enabled": map[label] = false
            default: continue
            }
        }
        return map
    }
}
