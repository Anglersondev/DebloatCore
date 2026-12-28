import Foundation

/// O que mudou de tamanho entre duas análises da mesma pasta. Adaptado de PureMac (StorageComparison), MIT © PureMac.
public struct FolderComparison: Equatable, Sendable {
    public enum Change: Equatable, Sendable { case new, delta(Int64) }

    public let net: Int64
    public let changes: [String: Change]
    /// Itens que estavam na análise anterior e não aparecem mais.
    public let missing: [String]

    public init(previous: [String: Int64], current: [String: Int64]) {
        net = current.values.reduce(0, +) - previous.values.reduce(0, +)
        var out: [String: Change] = [:]
        for (path, bytes) in current {
            guard let old = previous[path] else { out[path] = .new; continue }
            if old != bytes { out[path] = .delta(bytes - old) }
        }
        changes = out
        missing = previous.keys.filter { current[$0] == nil }.sorted()
    }
}
