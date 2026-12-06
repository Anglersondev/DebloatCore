import Foundation

/// Estatísticas de arquivos de diagnóstico. O relatório exportável contém
/// datas e contagens, sem nomes de arquivos, caminhos ou conteúdo dos relatórios.
public struct IncidentSummary: Codable, Equatable, Sendable {
    public enum Kind: String, CaseIterable, Codable, Sendable {
        case crash, possiblePanic, unresponsive, ipsReport

        static func classify(_ filename: String) -> Kind? {
            let name = filename.lowercased()
            if name.hasSuffix(".panic") || (name.hasPrefix("panic-") && name.hasSuffix(".ips")) {
                return .possiblePanic
            }
            if name.hasSuffix(".crash") { return .crash }
            if name.hasSuffix(".hang") || name.hasSuffix(".spin") || name.hasSuffix(".spindump") { return .unresponsive }
            if name.hasSuffix(".ips") { return .ipsReport }
            return nil
        }
    }

    public struct Group: Codable, Equatable, Sendable, Identifiable {
        public let kind: Kind
        public let count: Int
        public let newest: Date
        public var id: Kind { kind }
    }

    public let from: Date
    public let to: Date
    public let locationsRead: Int
    public let locationsUnavailable: Int
    public let groups: [Group]

    public init(files: [(name: String, date: Date)], endingAt end: Date, since start: Date,
                locationsRead: Int, locationsUnavailable: Int) {
        from = start
        to = end
        self.locationsRead = locationsRead
        self.locationsUnavailable = locationsUnavailable
        var byKind: [Kind: (count: Int, newest: Date)] = [:]
        for file in files where file.date >= start && file.date <= end {
            guard let kind = Kind.classify(file.name) else { continue }
            let previous = byKind[kind] ?? (0, file.date)
            byKind[kind] = (previous.count + 1, max(previous.newest, file.date))
        }
        groups = Kind.allCases.compactMap { kind in
            byKind[kind].map { Group(kind: kind, count: $0.count, newest: $0.newest) }
        }
    }
}
