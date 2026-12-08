import Foundation

// Sessões de agentes, servidores MCP repetidos e heurísticas de vazamento adaptadas do
// Leftovers (Sources/Leftovers/Agents/* e Classification/LeakDetector.swift, AncestryIndex.swift,
// Thresholds.swift, ProtectionPolicy.swift). MIT © 2026 Arpit Agarwal. Ver THIRD_PARTY_NOTICES.md.

/// O que o detector precisa saber de um processo. Argumentos ficam só na memória,
/// para classificar; a interface mostra apenas o nome do servidor MCP derivado deles.
public struct ProcessFacts: Sendable, Hashable, Identifiable {
    public var id: Int32 { pid }
    public var pid: Int32
    public var ppid: Int32
    public var uid: UInt32
    public var name: String
    public var path: String
    /// O executável está dentro de um pacote .app.
    public var isAppBundle: Bool
    public var footprint: UInt64
    public var resident: UInt64
    public var age: TimeInterval
    public var cpuPercent: Double?
    public var workingDirectory: String?
    public var arguments: [String]

    public init(pid: Int32, ppid: Int32, uid: UInt32, name: String, path: String, isAppBundle: Bool,
                footprint: UInt64, resident: UInt64, age: TimeInterval, cpuPercent: Double?,
                workingDirectory: String? = nil, arguments: [String] = []) {
        self.pid = pid; self.ppid = ppid; self.uid = uid; self.name = name; self.path = path
        self.isAppBundle = isAppBundle; self.footprint = footprint; self.resident = resident; self.age = age
        self.cpuPercent = cpuPercent; self.workingDirectory = workingDirectory; self.arguments = arguments
    }
}

public enum AgentKind: String, CaseIterable, Codable, Sendable {
    case claudeCode = "Claude Code"
    case codex = "Codex"
    case geminiCLI = "Gemini CLI"
    case cursorAgent = "Cursor Agent"
    case aider = "Aider"
    case openCode = "OpenCode"

    public static func detect(path: String, name: String, arguments: [String]) -> AgentKind? {
        if path.contains("/claude/versions/") || name == "claude" { return .claudeCode }
        if name == "codex" || (path.contains("/codex/") && name.hasPrefix("codex")) { return .codex }
        if name == "cursor-agent" { return .cursorAgent }
        if name == "opencode" { return .openCode }
        let scripts = arguments.dropFirst().prefix(2).map { ($0 as NSString).lastPathComponent }
        if scripts.contains("gemini") { return .geminiCLI }
        if scripts.contains("aider") { return .aider }
        return nil
    }

    /// Só estes processos precisam dos argumentos para serem reconhecidos.
    public static func needsArguments(name: String) -> Bool {
        name == "node" || name == "Python" || name.hasPrefix("python") || name == "bun" || name == "deno"
    }
}

public struct ToolServer: Sendable, Hashable {
    public var name: String
    public var pid: Int32
    public var footprint: UInt64
}

public struct AgentSession: Sendable, Identifiable, Hashable {
    public var id: Int32 { root.pid }
    public var kind: AgentKind
    public var root: ProcessFacts
    public var members: [ProcessFacts]
    public var toolServers: [ToolServer]
    public var totalFootprint: UInt64 { members.reduce(0) { $0 + $1.footprint } }
    public var project: String {
        root.workingDirectory.flatMap { $0 == "/" ? nil : ($0 as NSString).lastPathComponent } ?? "—"
    }
}

public struct DuplicatedToolServer: Sendable, Identifiable, Hashable {
    public var id: String { name }
    public var name: String
    public var processCount: Int
    public var sessionCount: Int
    public var totalFootprint: UInt64
}

public enum LeakReason: Sendable, Hashable {
    case hoardingSwappedMemory(footprint: UInt64, resident: UInt64)
    case workingDirectoryDeleted(path: String)
    case detachedDevProcess(age: TimeInterval)
    case largeWhileIdle(footprint: UInt64)
    case growing(bytesPerMinute: Double)

    public var explanation: LocalizedText {
        switch self {
        case .hoardingSwappedMemory:
            return LocalizedText(ptBR: "Parado há muito tempo e com a maior parte da memória comprimida ou em swap.",
                                 en: "Idle for a long time with most of its memory compressed or swapped.")
        case .workingDirectoryDeleted(let path):
            return LocalizedText(ptBR: "A pasta do projeto em que ele rodava foi apagada (\((path as NSString).lastPathComponent)).",
                                 en: "The project folder it ran in was deleted (\((path as NSString).lastPathComponent)).")
        case .detachedDevProcess(let age):
            let h = String(format: "%.0f", age / 3600)
            return LocalizedText(ptBR: "Ferramenta de desenvolvimento sem janela nem terminal há \(h) h.",
                                 en: "Developer tool with no window or terminal for \(h) h.")
        case .largeWhileIdle:
            return LocalizedText(ptBR: "Usa muita memória sem fazer nada há mais de uma hora.",
                                 en: "Uses a lot of memory while doing nothing for over an hour.")
        case .growing:
            return LocalizedText(ptBR: "A memória não para de crescer.", en: "Its memory keeps growing.")
        }
    }
}

public struct LeakFinding: Sendable, Identifiable, Hashable {
    public var id: Int32 { process.pid }
    public var process: ProcessFacts
    public var reason: LeakReason
}

public enum LeakDetector {
    public enum Thresholds {
        public static let gibibyte: UInt64 = 1 << 30
        public static let hoardingMinFootprint: UInt64 = 2 * gibibyte
        public static let hoardingSwappedRatio: Double = 4
        public static let hoardingMinAge: TimeInterval = 3_600
        public static let detachedMinAge: TimeInterval = 12 * 3_600
        public static let largeIdleFootprint: UInt64 = 8 * gibibyte
        public static let largeIdleMinAge: TimeInterval = 3_600
        public static let idleCPUPercent: Double = 1
        /// Crescimento contínuo acima disto (com pelo menos 10 min de observação) é sinalizado.
        public static let growthBytesPerMinute: Double = 50 * 1_048_576
    }

    public static let devRuntimes: Set<String> = [
        "node", "next-server", "npm", "npx", "pnpm", "yarn", "bun", "deno",
        "ruby", "java", "uvicorn", "gunicorn", "vite", "esbuild", "tsc",
    ]

    /// Processos que nunca são sugeridos para encerrar.
    public static let coreNames: Set<String> = [
        "WindowServer", "loginwindow", "Dock", "Finder", "SystemUIServer",
        "ControlCenter", "NotificationCenter", "WindowManager", "Spotlight",
        "launchd", "kernel_task", "cfprefsd", "distnoted", "coreaudiod",
        "universalaccessd", "sharingd", "tccd", "secd", "trustd", "lsd",
        "usernoted", "pboard", "UserEventAgent", "coreservicesd", "mds",
        "mds_stores", "mdworker_shared", "talagentd", "TextInputMenuAgent",
        "AirPlayUIAgent", "WallpaperAgent", "useractivityd", "rapportd",
    ]

    public static func isDevRuntime(_ name: String) -> Bool {
        devRuntimes.contains(name) || name.hasPrefix("python") || name.hasPrefix("Python")
    }

    public static func isShippedWithMacOS(_ path: String) -> Bool {
        ["/System/", "/usr/bin/", "/usr/sbin/", "/usr/libexec/", "/sbin/", "/bin/", "/Library/Apple/"].contains { path.hasPrefix($0) }
    }

    /// O app só oferece encerrar processos da própria conta, fora do macOS e fora da lista de proteção.
    public static func canSuggestStopping(_ p: ProcessFacts, uid: UInt32, selfPID: Int32) -> Bool {
        p.pid > 1 && p.pid != selfPID && p.uid == uid && !coreNames.contains(p.name) && !isShippedWithMacOS(p.path)
    }

    public static func findings(_ processes: [ProcessFacts], growth: [Int32: Double] = [:],
                                uid: UInt32, selfPID: Int32,
                                directoryExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> [LeakFinding] {
        let byPID = Dictionary(processes.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        return processes.compactMap { p -> LeakFinding? in
            guard canSuggestStopping(p, uid: uid, selfPID: selfPID) else { return nil }
            return reason(for: p, byPID: byPID, growth: growth[p.pid], directoryExists: directoryExists)
                .map { LeakFinding(process: p, reason: $0) }
        }.sorted { $0.process.footprint > $1.process.footprint }
    }

    static func reason(for p: ProcessFacts, byPID: [Int32: ProcessFacts], growth: Double?,
                       directoryExists: (String) -> Bool) -> LeakReason? {
        let idle = p.cpuPercent.map { $0 < Thresholds.idleCPUPercent } ?? false
        if idle, p.footprint >= Thresholds.hoardingMinFootprint, p.age >= Thresholds.hoardingMinAge,
           Double(p.footprint) / Double(max(p.resident, 1)) >= Thresholds.hoardingSwappedRatio {
            return .hoardingSwappedMemory(footprint: p.footprint, resident: p.resident)
        }
        if !p.isAppBundle, isDevRuntime(p.name) {
            if let cwd = p.workingDirectory, cwd != "/", !directoryExists(cwd) {
                return .workingDirectoryDeleted(path: cwd)
            }
            if idle, p.age >= Thresholds.detachedMinAge, isDetached(p, byPID: byPID) {
                return .detachedDevProcess(age: p.age)
            }
        }
        if let g = growth, g >= Thresholds.growthBytesPerMinute { return .growing(bytesPerMinute: g) }
        if idle, p.footprint >= Thresholds.largeIdleFootprint, p.age >= Thresholds.largeIdleMinAge {
            return .largeWhileIdle(footprint: p.footprint)
        }
        return nil
    }

    /// Sobe pela árvore: se chega ao launchd sem passar por um app, o processo ficou órfão.
    static func isDetached(_ p: ProcessFacts, byPID: [Int32: ProcessFacts]) -> Bool {
        var current = p
        for _ in 0..<64 {
            if current.isAppBundle { return false }
            if current.ppid <= 1 { return isDevRuntime(current.name) }
            guard let parent = byPID[current.ppid] else { return false }
            current = parent
        }
        return false
    }

    // MARK: Sessões de agentes

    public static func sessions(_ processes: [ProcessFacts]) -> [AgentSession] {
        let children = Dictionary(grouping: processes, by: \.ppid)
        let byPID = Dictionary(processes.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        // Agentes podem vir dentro de um .app (ex.: CodexCLI.app, claude.app do Claude Desktop).
        let roots = processes.compactMap { p -> (AgentKind, ProcessFacts)? in
            AgentKind.detect(path: p.path, name: p.name, arguments: p.arguments).map { ($0, p) }
        }
        let rootPIDs = Set(roots.map(\.1.pid))
        func hasAncestorRoot(_ p: ProcessFacts) -> Bool {
            var parent = p.ppid
            for _ in 0..<64 {
                if rootPIDs.contains(parent) { return true }
                guard parent > 1, let next = byPID[parent] else { return false }
                parent = next.ppid
            }
            return false
        }
        return roots.filter { !hasAncestorRoot($0.1) }.map { kind, root in
            var members = [root]
            var queue = [root.pid]
            var seen: Set<Int32> = [root.pid]
            while let pid = queue.popLast() {
                for child in children[pid] ?? [] where seen.insert(child.pid).inserted {
                    members.append(child)
                    queue.append(child.pid)
                }
            }
            let servers = members.dropFirst().compactMap { m in
                toolServerName(m.arguments).map { ToolServer(name: $0, pid: m.pid, footprint: m.footprint) }
            }
            return AgentSession(kind: kind, root: root, members: members, toolServers: servers)
        }.sorted { $0.totalFootprint > $1.totalFootprint }
    }

    /// `npm exec @google-cloud/observability-mcp` → "observability-mcp".
    public static func toolServerName(_ arguments: [String]) -> String? {
        let scriptExtensions: Set<String> = ["js", "mjs", "cjs", "ts", "py"]
        for argument in arguments.dropFirst() {
            var component = (argument as NSString).lastPathComponent
            if scriptExtensions.contains((component as NSString).pathExtension) {
                component = (component as NSString).deletingPathExtension
            }
            guard component.localizedCaseInsensitiveContains("mcp") else { continue }
            if let at = component.lastIndex(of: "@"), at != component.startIndex { component = String(component[..<at]) }
            // `@playwright/mcp@latest` → "playwright/mcp", em vez de só "mcp".
            if component.lowercased() == "mcp" {
                let parent = ((argument as NSString).deletingLastPathComponent as NSString).lastPathComponent
                if !parent.isEmpty, parent != "/" { component = parent.trimmingCharacters(in: CharacterSet(charactersIn: "@")) + "/" + component }
            }
            return component
        }
        return nil
    }

    /// O mesmo servidor MCP aberto por mais de uma sessão: cada sessão gasta memória com uma cópia.
    public static func duplicatedToolServers(_ sessions: [AgentSession]) -> [DuplicatedToolServer] {
        var processes: [String: [ToolServer]] = [:]
        var sessionCounts: [String: Int] = [:]
        for s in sessions {
            for server in s.toolServers { processes[server.name, default: []].append(server) }
            for name in Set(s.toolServers.map(\.name)) { sessionCounts[name, default: 0] += 1 }
        }
        return processes.compactMap { name, list in
            let count = sessionCounts[name] ?? 0
            guard count > 1 else { return nil }
            return DuplicatedToolServer(name: name, processCount: list.count, sessionCount: count,
                                        totalFootprint: list.reduce(0) { $0 + $1.footprint })
        }.sorted { $0.totalFootprint > $1.totalFootprint }
    }
}

/// Mede o crescimento de memória por processo entre amostras (bytes por minuto).
public struct MemoryGrowthTracker: Sendable {
    private var history: [Int32: (start: Date, first: UInt64, last: UInt64, rising: Int, samples: Int)] = [:]
    public init() {}

    /// Considera crescimento só depois de 10 min observando e com a memória subindo na maioria das amostras.
    public mutating func update(_ processes: [ProcessFacts], at now: Date = Date()) -> [Int32: Double] {
        var next: [Int32: (Date, UInt64, UInt64, Int, Int)] = [:]
        var out: [Int32: Double] = [:]
        for p in processes {
            if let h = history[p.pid] {
                let rising = h.rising + (p.footprint > h.last ? 1 : 0)
                let samples = h.samples + 1
                next[p.pid] = (h.start, h.first, p.footprint, rising, samples)
                let minutes = now.timeIntervalSince(h.start) / 60
                if minutes >= 10, p.footprint > h.first, Double(rising) / Double(samples) >= 0.7 {
                    out[p.pid] = Double(p.footprint - h.first) / minutes
                }
            } else {
                next[p.pid] = (now, p.footprint, p.footprint, 0, 0)
            }
        }
        history = next
        return out
    }
}
