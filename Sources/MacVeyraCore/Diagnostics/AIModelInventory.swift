import Foundation

/// Inventário do serviço de modelos do macOS. A consulta por conjunto às vezes responde 0 para um conjunto
/// que está no disco; o inventário lista cada item presente. Adaptado de RemoveMacAI 1.7.0, MIT © 2026 omlahore.
public struct AIModelInventory: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        /// `nil` quando o macOS não informou se o conjunto está no Mac.
        public var isPresent: Bool?
        /// `nil` quando algum item não informou o tamanho: um total parcial pareceria completo.
        public var bytes: Int64?
    }

    private var sizes: [String: Int64] = [:]
    private var unknownTypes: Set<String> = []
    private var unidentified = false

    public init(_ info: [String: Any]) {
        let assets = info["SystemAssets"] as? [Any] ?? []
        unidentified = assets.isEmpty
        for item in assets {
            let asset = item as? [String: Any]
            let present = asset?["isPresentOnDevice"] as? Bool
            if present == false { continue }
            guard let meta = asset?["metadata"] as? [String: Any],
                  // O macOS omite a chave curta em alguns registros e deixa só a longa.
                  let type = (meta["AssetType"] ?? meta["com.apple.UnifiedAssetFramework.AssetType"]) as? String, !type.isEmpty
            else { unidentified = true; continue }
            guard present == true else { unknownTypes.insert(type); continue }
            let total = sizes[type] ?? 0
            let size = meta["com.apple.UnifiedAssetFramework.UnarchivedSize"] ?? meta["_UnarchivedSize"]
            if let size, let n = Int64("\(size)"), n >= 0, n <= Int64.max - total {
                sizes[type] = total + n
            } else {
                sizes[type] = total
                unknownTypes.insert(type)
            }
        }
    }

    public func entry(for type: String) -> Entry {
        let complete = !unidentified && !unknownTypes.contains(type)
        if let size = sizes[type] { return Entry(isPresent: true, bytes: complete ? size : nil) }
        return complete ? Entry(isPresent: false, bytes: 0) : Entry(isPresent: nil, bytes: nil)
    }
}
