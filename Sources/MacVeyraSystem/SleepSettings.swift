import Foundation
import MacVeyraCore

/// Ajustes de repouso do `pmset` (ideias do macos-debloater, só como referência). Mudar exige senha,
/// então o DebloatCore só lê e mostra o comando. Hibernação, térmico e proteções da bateria ficam de fora.
public enum SleepSettings {
    public struct Setting: Identifiable, Sendable {
        public var id: String { key }
        public var key: String
        public var title: LocalizedText
        public var detail: LocalizedText
        /// Valor atual por fonte ("Battery Power", "AC Power").
        public var values: [String: String]
        public var suggested: String
        public var command: String { "sudo pmset -a \(key) \(suggested)" }
        public var isSuggested: Bool { !values.isEmpty && values.values.allSatisfy { $0 == suggested } }
    }

    static let known: [(String, LocalizedText, LocalizedText, String)] = [
        ("powernap", LocalizedText(ptBR: "Power Nap", en: "Power Nap"),
         LocalizedText(ptBR: "Acorda o Mac durante o repouso para buscar e-mails e backups. Desligar economiza bateria.",
                       en: "Wakes the Mac while asleep to fetch mail and backups. Turning it off saves battery."), "0"),
        ("tcpkeepalive", LocalizedText(ptBR: "Manter a rede no repouso", en: "Keep network alive while asleep"),
         LocalizedText(ptBR: "Desligar economiza energia, mas o Buscar Mac e o acesso remoto podem não achar o Mac dormindo.",
                       en: "Turning it off saves power, but Find My and remote access may not reach a sleeping Mac."), "0"),
        ("womp", LocalizedText(ptBR: "Acordar pela rede", en: "Wake for network access"),
         LocalizedText(ptBR: "Permite outro aparelho acordar o Mac pela rede.", en: "Lets another device wake the Mac over the network."), "0"),
        ("proximitywake", LocalizedText(ptBR: "Acordar com o iPhone ou Watch por perto", en: "Wake when iPhone or Watch is near"),
         LocalizedText(ptBR: "O Mac acorda sozinho quando seus aparelhos chegam perto.", en: "The Mac wakes when your devices come close."), "0"),
    ]

    public static func read() -> [Setting] {
        guard let out = try? ProcessRunner.run("/usr/bin/pmset", ["-g", "custom"], timeout: 10), out.status == 0 else { return [] }
        var source = ""
        var values: [String: [String: String]] = [:]
        for raw in out.stdout.split(separator: "\n") {
            let line = String(raw)
            if !line.hasPrefix(" ") { source = line.trimmingCharacters(in: CharacterSet(charactersIn: ": ")); continue }
            let parts = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard parts.count >= 2 else { continue }
            values[parts[0], default: [:]][source] = parts.last
        }
        return known.compactMap { key, title, detail, suggested in
            guard let v = values[key] else { return nil }
            return Setting(key: key, title: title, detail: detail, values: v, suggested: suggested)
        }
    }
}
