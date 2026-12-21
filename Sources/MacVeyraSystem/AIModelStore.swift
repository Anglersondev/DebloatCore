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
    }

    public static var isAvailable: Bool {
        MVUAFLoad() && NSClassFromString("UAFXPCProxyServiceInterface") != nil
    }

    public static func status(_ catalog: Catalog) -> [Status] {
        guard MVUAFLoad() else { return catalog.aiModelSets.map { Status(modelSet: $0, bytes: nil) } }
        return catalog.aiModelSets.map { set in
            var error: NSError?
            let b = MVUAFDownloadedBytes(set.setName, &error)
            return Status(modelSet: set, bytes: b >= 0 ? b : nil)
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
        for set in modelSets where attempted.insert(set.setName).inserted {
            var probeError: NSError?
            let bytes = MVUAFDownloadedBytes(set.setName, &probeError)
            if bytes == 0 { continue }
            if bytes < 0 {
                let reason = LocalizedText(ptBR: "tamanho indisponível", en: "download size unavailable").localized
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
