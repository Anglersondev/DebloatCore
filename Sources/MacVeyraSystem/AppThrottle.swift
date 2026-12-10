import AppKit
import Darwin
import Foundation
import MacVeyraCore

/// Mandar um app para os núcleos de eficiência (prioridade de segundo plano) ou congelá-lo
/// (SIGSTOP/SIGCONT). Ideias do AppWrangler e do GreenRAM, reimplementadas do zero.
/// Tudo é temporário: vale enquanto o app estiver aberto e é desfeito ao sair do DebloatCore.
/// O estado vai para disco antes de agir, para retomar apps congelados se o DebloatCore cair.
public final class AppThrottle: @unchecked Sendable {
    public enum Mode: String, Codable, Sendable { case background, frozen }

    struct Record: Codable, Hashable {
        var pid: Int32
        var start: Date?
        var mode: Mode
    }

    public static let shared = AppThrottle()
    private let lock = NSLock()
    private let stateURL: URL
    private var records: [Record] = []

    /// Apps que nunca são congelados nem rebaixados.
    public static let neverTouch: Set<String> = [
        "com.apple.finder", "com.apple.dock", "com.apple.systemuiserver", "com.apple.loginwindow",
        "com.apple.controlcenter", "com.apple.notificationcenterui", "com.apple.Spotlight",
        "com.apple.ActivityMonitor", "com.apple.systempreferences",
        AppIdentity.bundleIdentifier,
    ]

    /// Congelar um terminal trava os comandos que rodam nele.
    public static let terminals: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "net.kovidgoyal.kitty",
        "io.alacritty", "com.github.wez.wezterm", "com.mitchellh.ghostty",
    ]

    init(stateURL: URL = AppIdentity.supportDirectory().appendingPathComponent("throttle.json")) {
        self.stateURL = stateURL
        if let data = try? Data(contentsOf: stateURL), let r = try? JSONDecoder().decode([Record].self, from: data) {
            records = r
        }
    }

    public enum Refusal: Error, CustomStringConvertible {
        case protected, terminal, otherUser, frontmost
        public var description: String {
            switch self {
            case .protected: return LocalizedText(ptBR: "Este app é protegido.", en: "This app is protected.").localized
            case .terminal: return LocalizedText(ptBR: "Congelar um terminal travaria os comandos nele.", en: "Freezing a terminal would hang its commands.").localized
            case .otherUser: return LocalizedText(ptBR: "O app é de outro usuário.", en: "The app belongs to another user.").localized
            case .frontmost: return LocalizedText(ptBR: "Não dá para congelar o app em uso.", en: "Can't freeze the app in use.").localized
            }
        }
    }

    public func mode(of pid: Int32) -> Mode? {
        lock.lock(); defer { lock.unlock() }
        return records.first { $0.pid == pid }?.mode
    }

    public func check(_ app: NSRunningApplication, for mode: Mode) throws {
        let id = app.bundleIdentifier ?? ""
        if Self.neverTouch.contains(id) || app.bundleURL?.path.hasPrefix("/System/") == true || app.processIdentifier == getpid() {
            throw Refusal.protected
        }
        if mode == .frozen && Self.terminals.contains(id) { throw Refusal.terminal }
        if mode == .frozen && app.isActive { throw Refusal.frontmost }
        guard let s = ProcessProbe.sample(pid: app.processIdentifier), s.uid == getuid() else { throw Refusal.otherUser }
    }

    /// O app e os auxiliares pelos quais ele responde (renderizadores, GPU etc.).
    static func family(of pid: Int32) -> [ProcessSample] {
        ProcessProbe.snapshot().filter { $0.uid == getuid() && ($0.pid == pid || $0.responsiblePID == pid) }
    }

    public func apply(_ mode: Mode, to app: NSRunningApplication) throws {
        try check(app, for: mode)
        let pid = app.processIdentifier
        let start = ProcessProbe.sample(pid: pid)?.startTime
        lock.lock()
        records.removeAll { $0.pid == pid }
        records.append(Record(pid: pid, start: start, mode: mode))
        persistLocked()
        lock.unlock()
        for p in Self.family(of: pid) {
            switch mode {
            case .background: _ = setpriority(PRIO_DARWIN_PROCESS, id_t(p.pid), PRIO_DARWIN_BG)
            case .frozen: _ = kill(p.pid, SIGSTOP)
            }
        }
        if mode == .frozen { scheduleThaw(pid: pid, start: start) }
    }

    /// Um app congelado não consegue responder ao clique no Dock, então nem sempre dá para
    /// perceber que ele foi aberto de novo. Por segurança, ele volta sozinho depois deste tempo.
    public static let maximumFreeze: TimeInterval = 30 * 60

    private func scheduleThaw(pid: Int32, start: Date?) {
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + Self.maximumFreeze) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let stillFrozen = self.records.contains { $0.pid == pid && $0.mode == .frozen && $0.start == start }
            self.lock.unlock()
            if stillFrozen { self.release(pid: pid) }
        }
    }

    /// `true` quando há algum app congelado agora.
    public var hasFrozenApps: Bool {
        lock.lock(); defer { lock.unlock() }
        return records.contains { $0.mode == .frozen }
    }

    public func release(pid: Int32) {
        lock.lock()
        let record = records.first { $0.pid == pid }
        records.removeAll { $0.pid == pid }
        persistLocked()
        lock.unlock()
        guard let record else { return }
        undo(record)
    }

    /// Desfaz tudo: chamado ao sair do DebloatCore e ao abrir (caso ele tenha caído).
    public func releaseAll() {
        lock.lock()
        let all = records
        records = []
        persistLocked()
        lock.unlock()
        all.forEach(undo)
    }

    private func undo(_ r: Record) {
        guard let s = ProcessProbe.sample(pid: r.pid), s.uid == getuid() else { return }
        // PID reaproveitado por outro processo: não mexe.
        if let a = r.start, let b = s.startTime, abs(a.timeIntervalSince(b)) > 1 { return }
        for p in Self.family(of: r.pid) {
            switch r.mode {
            case .background: _ = setpriority(PRIO_DARWIN_PROCESS, id_t(p.pid), 0)
            case .frozen: _ = kill(p.pid, SIGCONT)
            }
        }
    }

    private func persistLocked() {
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if records.isEmpty { try? FileManager.default.removeItem(at: stateURL); return }
        if let data = try? JSONEncoder().encode(records) { try? data.write(to: stateURL, options: .atomic) }
    }
}

/// Quando cada app foi usado pela última vez (enquanto o DebloatCore está aberto).
@MainActor
public final class AppActivityTracker {
    public private(set) var lastActive: [Int32: Date] = [:]
    public let startedAt = Date()
    private var observer: NSObjectProtocol?

    public init() {
        if let front = NSWorkspace.shared.frontmostApplication { lastActive[front.processIdentifier] = Date() }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            // Quem abre um app congelado espera que ele responda: retoma na hora.
            if AppThrottle.shared.mode(of: pid) == .frozen { AppThrottle.shared.release(pid: pid) }
            MainActor.assumeIsolated { self?.lastActive[pid] = Date() }
        }
    }

    /// Sem uso registrado: conta desde que o app (ou o DebloatCore) abriu, o que for mais recente.
    public func idleTime(of app: NSRunningApplication, now: Date = Date()) -> TimeInterval {
        if app.isActive { return 0 }
        let since = lastActive[app.processIdentifier] ?? max(app.launchDate ?? startedAt, startedAt)
        return now.timeIntervalSince(since)
    }
}
