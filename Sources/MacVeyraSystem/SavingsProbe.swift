import AppKit
import Foundation
import MacVeyraCore

/// Mede a memória uma vez, a pedido. Não deixa timer, monitor nem processo em segundo plano.
public enum SavingsProbe {
    public enum ProbeError: LocalizedError {
        case memoryUnavailable
        public var errorDescription: String? {
            LocalizedText(ptBR: "Não foi possível ler a memória deste Mac.", en: "Could not read this Mac's memory.").localized
        }
    }

    /// Cinco leituras em 4 segundos e uma leitura dos serviços. Rode fora da thread principal.
    public static func measure(catalog: Catalog, backend: SystemBackend, readings: Int = 5,
                               interval: TimeInterval = 1) throws -> SavingsSnapshot {
        var samples: [MemorySnapshot] = []
        for i in 0..<max(1, readings) {
            if i > 0 { Thread.sleep(forTimeInterval: interval) }
            if let m = MemoryProbe.snapshot() { samples.append(m) }
        }
        guard let last = samples.last, let used = SavingsSnapshot.median(samples.map(\.used)) else { throw ProbeError.memoryUnavailable }
        // O próprio app não entra na conta: ele pode estar aberto só para medir.
        let own = ProcessProbe.sample(pid: getpid())?.footprintBytes ?? 0
        backend.refreshObservedState()
        let disabled = catalog.services.map(\.label).filter { label in
            backend.serviceDomains(label: label).contains { (try? backend.isServiceDisabled(label: label, domain: $0)) == true }
        }
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .compactMap(\.bundleIdentifier).filter { $0 != AppIdentity.bundleIdentifier }
        return SavingsSnapshot(date: Date(), uptime: ProcessInfo.processInfo.systemUptime,
                               macOS: "\(MacOSVersion.current) (\(Sysctl.string("kern.osversion") ?? "?"))",
                               physical: last.physical, used: used > own ? used - own : used,
                               spread: (samples.map(\.used).max() ?? 0) - (samples.map(\.used).min() ?? 0), swapUsed: last.swapUsed,
                               pressure: last.pressure.rawValue, processCount: ProcessProbe.allPIDs().count,
                               services: services(catalog: catalog), disabled: Set(disabled), openApps: Set(apps))
    }

    /// Memória de cada serviço do catálogo em execução. O `top` do macOS informa a memória também
    /// dos processos do sistema, que o app não consegue ler sozinho.
    public static func services(catalog: Catalog) -> [String: UInt64]? {
        let uid = getuid()
        guard let top = try? ProcessRunner.run("/usr/bin/top", ["-l", "1", "-stats", "pid,mem"], timeout: 15), top.status == 0 else { return nil }
        let sizes = ServiceMemoryParser.footprints(top.stdout)
        guard !sizes.isEmpty else { return nil }
        let known = Set(catalog.services.map(\.label))
        var totals: [String: UInt64] = [:]
        var seen = Set<Int32>()
        for domain in ["system", "gui/\(uid)", "user/\(uid)"] {
            guard let out = try? ProcessRunner.run("/bin/launchctl", ["print", domain]), out.status == 0 else {
                // Sem os domínios principais, a soma ficaria pequena e pareceria economia.
                if domain == "user/\(uid)" { continue }
                return nil
            }
            for (pid, label) in ServiceMemoryParser.runningServices(out.stdout) where known.contains(label) && seen.insert(pid).inserted {
                totals[label, default: 0] += sizes[pid] ?? 0
            }
        }
        return totals
    }
}

/// O mac-os-debloat instala um daemon root que desliga os serviços de novo a cada início e a cada
/// 5 minutos. Voltar ao padrão com ele instalado dura pouco: a pessoa precisa saber antes.
public enum OtherDebloatTool {
    public static let daemonLabel = "io.github.oleksandrkrupko.debloat"
    public static let removalCommand = "python3 \"/Library/Application Support/mac-os-debloat/debloat\" --enable-all"

    public static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: "/Library/LaunchDaemons/\(daemonLabel).plist")
    }
}

/// CPU e memória gastas pelo próprio DebloatCore, sem consultar outros processos.
public struct SelfUsage: Sendable {
    public var uptime: TimeInterval
    public var cpuSeconds: TimeInterval
    public var footprint: UInt64

    public static func read() -> SelfUsage? {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return nil }
        func seconds(_ t: timeval) -> TimeInterval { TimeInterval(t.tv_sec) + TimeInterval(t.tv_usec) / 1_000_000 }
        return SelfUsage(uptime: ProcessInfo.processInfo.systemUptime, cpuSeconds: seconds(usage.ru_utime) + seconds(usage.ru_stime),
                         footprint: ProcessProbe.sample(pid: getpid())?.footprintBytes ?? 0)
    }
}
