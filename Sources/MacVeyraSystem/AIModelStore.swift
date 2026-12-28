import Foundation
import MacVeyraCore
import MacVeyraExperimental

/// Modelos da Apple Intelligence baixados no Mac. EXPERIMENTAL: usa o Unified Asset Framework,
/// interface privada da Apple (mapeada pelo pared e pelo RemoveMacAI, MIT). Se a interface
/// mudar, tudo aqui falha de forma fechada e o app mostra "indisponível".
public enum AIModelStore {
    public struct Status: Identifiable, Sendable {
        public var id: String { modelSet.id }
        public var modelSet: AIModelSet
        /// `nil` quando o macOS não informou.
        public var bytes: Int64?
        /// `nil` quando não dá para saber se o conjunto está no Mac.
        public var isPresent: Bool?
    }

    public static var isAvailable: Bool {
        MVUAFLoad() && NSClassFromString("UAFXPCProxyServiceInterface") != nil
    }

    public static func status(_ catalog: Catalog) -> [Status] {
        guard MVUAFLoad() else { return catalog.aiModelSets.map { Status(modelSet: $0, bytes: nil, isPresent: nil) } }
        return status(of: catalog.aiModelSets)
    }

    private static func status(of sets: [AIModelSet]) -> [Status] {
        var error: NSError?
        let inventory = AIModelInventory(MVUAFInformation(&error) as? [String: Any] ?? [:])
        return sets.map { set in
            let entry = inventory.entry(for: set.assetType)
            if entry.isPresent != nil { return Status(modelSet: set, bytes: entry.bytes, isPresent: entry.isPresent) }
            // Sem inventário vale a consulta por conjunto. Um 0 dela não prova que o modelo saiu do disco.
            var statusError: NSError?
            let bytes = MVUAFDownloadedBytes(set.setName, &statusError)
            return bytes > 0 ? Status(modelSet: set, bytes: bytes, isPresent: true) : Status(modelSet: set, bytes: nil, isPresent: nil)
        }
    }

    /// Pede ao serviço de assets da Apple que libere os conjuntos. O macOS apaga os arquivos
    /// no próprio ritmo e volta a baixar se um recurso que usa o modelo continuar ligado,
    /// a menos que o perfil com o bloqueio de downloads esteja instalado.
    @discardableResult
    public static func remove(_ modelSets: [AIModelSet], timeout: TimeInterval = 120) throws -> Int {
        guard !modelSets.isEmpty else { throw BackendError.unsupported("lista vazia") }
        guard isAvailable else { throw BackendError.unsupported("serviço de modelos indisponível nesta versão do macOS") }
        let deadline = DispatchTime.now() + timeout
        var attempted = Set<String>()
        var accepted = 0
        var problems: [String] = []
        for current in status(of: modelSets) where attempted.insert(current.modelSet.setName).inserted {
            let set = current.modelSet
            if current.isPresent == false { continue }
            if current.isPresent == nil {
                let reason = LocalizedText(ptBR: "o macOS não informou se está baixado", en: "macOS didn't say whether it is downloaded").localized
                problems.append("\(set.title.localized): \(reason)")
                continue
            }
            do {
                if let error = try reset(set.setName, deadline: deadline) {
                    problems.append("\(set.title.localized): \(error.localizedDescription)")
                } else {
                    accepted += 1
                }
            } catch {
                // An interrupted request may have reached macOS. Do not retry or send the next set.
                problems.append("\(set.title.localized): \(error.localizedDescription)")
                break
            }
        }
        guard problems.isEmpty else {
            let count = LocalizedText(ptBR: "Pedidos aceitos: \(accepted).", en: "Requests accepted: \(accepted).").localized
            throw RemovalError(message: ([count] + problems).joined(separator: "\n"))
        }
        return accepted
    }

    private struct RemovalError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static func reset(_ name: String, deadline: DispatchTime) throws -> NSError? {
        let stopped = LocalizedText(ptBR: "A consulta ao serviço expirou. Confira os modelos restantes antes de tentar de novo.",
                                    en: "The model service timed out. Check the remaining models before trying again.").localized
        guard DispatchTime.now() < deadline else { throw RemovalError(message: stopped) }
        let semaphore = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: (error: Error?, receivedReply: Bool)?
        MVUAFResetAssetSets([name]) { error, receivedReply in
            result = (error, receivedReply)
            semaphore.signal()
        }
        guard semaphore.wait(timeout: deadline) == .success, let result else { throw RemovalError(message: stopped) }
        if !result.receivedReply, let error = result.error { throw error }
        return result.error.map { $0 as NSError }
    }
}
