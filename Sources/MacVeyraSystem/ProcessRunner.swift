import Foundation

/// Executa ferramentas do sistema com argumentos separados (sem shell),
/// caminho absoluto e tempo limite. Usado só para leituras e para ações do
/// domínio do usuário; nada aqui roda como root.
public enum ProcessRunner {
    public struct Output: Sendable {
        public var status: Int32
        public var stdout: String
        public var stderr: String
    }

    public static let allowedExecutables: Set<String> = [
        "/bin/launchctl", "/usr/bin/csrutil", "/usr/bin/fdesetup", "/usr/sbin/spctl", "/usr/bin/pmset",
        "/usr/bin/killall", "/usr/bin/profiles", "/usr/bin/mdutil", "/usr/sbin/system_profiler", "/usr/bin/tmutil",
    ]

    public static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval = 10) throws -> Output {
        guard allowedExecutables.contains(executable) else {
            throw NSError(domain: "MacVeyra.ProcessRunner", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "executável não permitido: \(executable)"])
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = arguments
        p.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "C"]
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        p.standardInput = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in done.signal() }
        try p.run()
        // Lê em paralelo para não travar quando a saída enche o buffer do pipe.
        var outData = Data(), errData = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async { outData = out.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter()
        DispatchQueue.global().async { errData = err.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        if done.wait(timeout: .now() + timeout) == .timedOut {
            p.terminate()
            _ = done.wait(timeout: .now() + 2)
            throw NSError(domain: "MacVeyra.ProcessRunner", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "tempo esgotado: \(executable)"])
        }
        group.wait()
        return Output(status: p.terminationStatus, stdout: String(decoding: outData, as: UTF8.self),
                      stderr: String(decoding: errData, as: UTF8.self))
    }
}
