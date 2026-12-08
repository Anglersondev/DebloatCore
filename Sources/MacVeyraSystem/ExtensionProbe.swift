import Foundation
import MacVeyraCore

/// Extensões registradas no PluginKit (Finder, Safari, compartilhamento, widgets, Quick Look…).
/// Desligar com `pluginkit -e ignore` vale só para a conta do usuário e é reversível;
/// ideia do machete (MIT), aqui com estado anterior registrado no diário.
public struct AppExtension: Identifiable, Hashable, Sendable {
    public var id: String
    public var version: String
    public var election: ExtensionElection
    public var path: String
    /// `NSExtensionPointIdentifier` do Info.plist (ex.: com.apple.FinderSync).
    public var point: String?

    /// App que contém a extensão.
    /// A primeira .app no caminho é a que o usuário reconhece (ex.: "Google Drive").
    public var containerApp: String? {
        guard let first = path.range(of: ".app/") else { return nil }
        return (String(path[..<first.lowerBound]) as NSString).lastPathComponent
    }

    public var isApple: Bool { id.hasPrefix("com.apple.") || path.hasPrefix("/System/") }

    public var kind: LocalizedText {
        switch point ?? "" {
        case "com.apple.FinderSync": return LocalizedText(ptBR: "Finder", en: "Finder")
        case let p where p.hasPrefix("com.apple.Safari"): return LocalizedText(ptBR: "Safari", en: "Safari")
        case "com.apple.share-services": return LocalizedText(ptBR: "Compartilhar", en: "Share")
        case "com.apple.widgetkit-extension", "com.apple.widget-extension": return LocalizedText(ptBR: "Widget", en: "Widget")
        case let p where p.hasPrefix("com.apple.quicklook"): return LocalizedText(ptBR: "Visualização Rápida", en: "Quick Look")
        case let p where p.hasPrefix("com.apple.fileprovider"): return LocalizedText(ptBR: "Arquivos na nuvem", en: "Cloud files")
        case "com.apple.services": return LocalizedText(ptBR: "Ações", en: "Actions")
        case "com.apple.photo-editing": return LocalizedText(ptBR: "Fotos", en: "Photos")
        case "com.apple.spotlight.import": return LocalizedText(ptBR: "Spotlight", en: "Spotlight")
        default: return LocalizedText(ptBR: "Outra", en: "Other")
        }
    }
}

public enum ExtensionProbe {
    /// Linha do `pluginkit -mAv`: `+    id(versão)\tUUID\tdata\tcaminho`.
    static func parse(_ text: String) -> [AppExtension] {
        var seen = Set<String>()
        var out: [AppExtension] = []
        for line in text.split(separator: "\n") {
            guard let first = line.first, let open = line.firstIndex(of: "("), let close = line[open...].firstIndex(of: ")") else { continue }
            let id = line[line.index(after: line.startIndex)..<open].trimmingCharacters(in: .whitespaces)
            guard OperationValidator.isValidLabel(id), seen.insert(id).inserted else { continue }
            let election: ExtensionElection
            switch first {
            case "+": election = .use
            case "-": election = .ignore
            default: election = .default
            }
            let fields = line.split(separator: "\t").map(String.init)
            out.append(AppExtension(id: id, version: String(line[line.index(after: open)..<close]),
                                    election: election, path: fields.count >= 4 ? fields[3] : "", point: nil))
        }
        return out
    }

    public static func list(includeApple: Bool = false) -> [AppExtension] {
        guard let out = try? ProcessRunner.run("/usr/bin/pluginkit", ["-mAv"], timeout: 20), out.status == 0 else { return [] }
        return parse(out.stdout).filter { includeApple || !$0.isApple }.map { e in
            var e = e
            if let info = NSDictionary(contentsOfFile: e.path + "/Contents/Info.plist") as? [String: Any],
               let ext = info["NSExtension"] as? [String: Any] {
                e.point = ext["NSExtensionPointIdentifier"] as? String
            }
            return e
        }.sorted { ($0.containerApp ?? "", $0.id) < ($1.containerApp ?? "", $1.id) }
    }

    public static func election(id: String) throws -> ExtensionElection? {
        guard OperationValidator.isValidLabel(id) else { return nil }
        let out = try ProcessRunner.run("/usr/bin/pluginkit", ["-mAv", "-i", id], timeout: 10)
        return parse(out.stdout).first { $0.id == id }?.election
    }
}
