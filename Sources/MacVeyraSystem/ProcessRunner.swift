import Foundation
import MacVeyraCore

/// Executa ferramentas do sistema com argumentos separados, sem shell.
public enum ProcessRunner {
    public struct Output: Sendable {
        public var status: Int32
        public var stdout: String
        public var stderr: String
    }

    public static let allowedExecutables: Set<String> = [
        "/bin/launchctl", "/usr/bin/csrutil", "/usr/bin/fdesetup", "/usr/sbin/spctl",
        "/usr/bin/top", "/usr/bin/pmset", "/usr/bin/mdutil", "/usr/bin/tmutil",
        "/usr/bin/pluginkit", "/usr/bin/qlmanage", "/usr/bin/atsutil", "/usr/sbin/pkgutil",
        "/opt/homebrew/bin/brew", "/usr/local/bin/brew",
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
    ]

    public static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval = 10) throws -> Output {
        guard allowedExecutables.contains(executable) else {
            throw BackendError.unsupported("executável não permitido: \(executable)")
        }
        guard timeout.isFinite, timeout > 0 else { throw BackendError.timedOut(executable) }

        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory.appendingPathComponent("DebloatCore-\(UUID())", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fileManager.removeItem(at: directory) }

        let out = directory.appendingPathComponent("stdout")
        let err = directory.appendingPathComponent("stderr")
        try Data().write(to: out)
        try Data().write(to: err)
        // Arquivos evitam bloqueio no pipe quando um filho perde ou herda o descritor de saída.
        let stdout = try FileHandle(forWritingTo: out)
        defer { try? stdout.close() }
        let stderr = try FileHandle(forWritingTo: err)
        defer { try? stderr.close() }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdout
        process.standardError = stderr
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        try process.run()

        if done.wait(timeout: .now() + timeout) == .timedOut {
            if process.isRunning { process.terminate() }
            throw BackendError.timedOut(executable)
        }
        return Output(status: process.terminationStatus, stdout: try read(out), stderr: try read(err))
    }

    private static func read(_ url: URL) throws -> String {
        let maximumOutput = 512 * 1024
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let result = try handle.read(upToCount: maximumOutput + 1) ?? Data()
        guard result.count <= maximumOutput else { throw BackendError.commandFailed("saída maior que o limite de leitura") }
        return String(decoding: result, as: UTF8.self)
    }
}
