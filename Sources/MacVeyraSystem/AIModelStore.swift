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
    public static func remove(_ modelSets: [AIModelSet], timeout: TimeInterval = 120) throws {
        let sets = modelSets.map(\.setName)
        guard !sets.isEmpty else { throw BackendError.unsupported("lista vazia") }
        guard isAvailable else { throw BackendError.unsupported("serviço de modelos indisponível nesta versão do macOS") }
        let semaphore = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var failure: Error?
        MVUAFResetAssetSets(sets) { error in
            failure = error
            semaphore.signal()
        }
        guard semaphore.wait(timeout: .now() + timeout) == .success else { throw BackendError.timedOut("UAF") }
        if let failure { throw failure }
    }
}
