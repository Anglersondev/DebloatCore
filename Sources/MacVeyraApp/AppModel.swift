import AppKit
import Foundation
import MacVeyraCore
import Observation
import MacVeyraSystem
import SwiftUI

/// Estado central do app. Coleta é sob demanda e só com a janela visível
/// (seção 37: sem monitoramento permanente obrigatório).
/// `@Observable`: cada tela redesenha só quando muda o que ela lê, em vez de todas
/// as telas a cada coleta de 5 s.
@MainActor
@Observable
final class AppModel {
    var selection: Module? = .dashboard
    var memory: MemorySnapshot?
    var memoryHistory = MemoryHistory(capacity: 240)
    var cpu: CPULoad?
    var groups: [ProcessAnalysis.AppGroup] = []
    var processCPU: [Int32: Double] = [:]
    var processes: [ProcessSample] = []
    /// Processos da própria conta com o necessário para achar vazamentos e sessões de agentes.
    var processFacts: [ProcessFacts] = []
    var memoryGrowth: [Int32: Double] = [:]
    let activity = AppActivityTracker()
    /// Novidades dos projetos de referência e aviso de macOS novo.
    let sources = SourceUpdates()
    var power: PowerStatus?
    var security: SecurityStatus?
    var volumes: [VolumeInfo] = []
    var info: SystemInfo = SystemInfoProbe.read()
    var serviceStates: [String: ServiceState] = [:]
    private(set) var serviceAvailability: [String: ServiceAvailability] = [:]
    /// Pedidos para ligar de novo os serviços de relatório de falha que estão desligados.
    private(set) var crashServicesOff: [SystemOperation] = []
    var transactions: [ChangeTransaction] = []
    /// Registros do Histórico que não puderam ser lidos.
    private(set) var unreadableTransactions = 0
    var recommendations: [Recommendation] = []
    var profiles: [OptimizationProfile] = []
    var activeProfileID: String? = UserDefaults.standard.string(forKey: "activeProfileID")
    var showInterruptedAlert = false
    var lastError: String?
    var isBusy = false
    private(set) var sampled = false
    private(set) var observationSample: ObservationSample?
    var performanceRun: ObservationRun?
    var performanceBaseline: ObservationRun?

    enum ServiceState: Equatable, Sendable { case active, disabled, mixed, absent, unknown }
    enum ServiceAvailability: Equatable, Sendable {
        case available
        case alreadyDisabled
        case blocked(BlockReason)
    }

    let catalog: Catalog
    let backend = LiveSystemBackend()
    let journal: TransactionJournal?
    private let sampler = SystemSampler()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var autoQuitTimer: Timer?
    private let pressureMonitor = MemoryPressureMonitor()
    private let work = DispatchQueue(label: "macveyra.probes", qos: .utility)
    @ObservationIgnored private var samplingInFlight = false
    @ObservationIgnored private var sampleTick = 0
    @ObservationIgnored private var refreshInFlight = false
    @ObservationIgnored private var serviceRefreshInFlight = false
    @ObservationIgnored private var quitAttempts: [Int32: QuitAttempt] = [:]

    private struct QuitAttempt {
        let launchedAt: Date?
        let nextTry: Date
        let delay: TimeInterval
    }

    init(catalog: Catalog) {
        self.catalog = catalog
        if let startPage = UserDefaults.standard.string(forKey: Preferences.startPage),
           let page = Module.startPages.first(where: { $0.rawValue == startPage }) {
            selection = page
        }
        journal = try? TransactionJournal.defaultJournal()
        profiles = BuiltInProfiles.all(catalog) + Self.loadUserProfiles(catalog: catalog)
        reloadHistory()
        showInterruptedAlert = !(journal?.incompleteTransactions().isEmpty ?? true)
    }

    /// macOS e build deste Mac, como "27.3 (26C5056a)".
    var currentMacOSLabel: String { "\(info.macOS) (\(info.build))" }

    var isNewerThanTestedMacOS: Bool {
        sources.catalog.map { info.macOS > $0.testedMacOS } ?? false
    }

    // MARK: Coleta

    func startSampling() {
        // O painel de economia mede a memória: a coleta do app não pode entrar na conta.
        guard timer == nil, selection != .savings else { return }
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshFast() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
        pressureMonitor.start { [weak self] _ in
            Task { @MainActor in self?.refreshFast() }
        }
        refreshFast()
    }

    /// Separado da coleta: precisa continuar com a janela em segundo plano ou minimizada.
    /// Com a opção desligada, cada passagem só lê uma preferência.
    func startAutoQuit() {
        guard autoQuitTimer == nil else { return }
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.autoQuitIdleApps() }
        }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
        autoQuitTimer = t
    }

    func stopSampling() {
        timer?.invalidate()
        timer = nil
        pressureMonitor.stop()
    }

    private func refreshFast() {
        guard timer != nil, !samplingInFlight else { return }
        samplingInFlight = true
        // Ler todos os processos é a parte cara da coleta. Só a cada 3 ciclos (15 s), a não ser
        // nas telas que mostram processos ao vivo. Memória e CPU totais continuam a cada 5 s.
        sampleTick += 1
        let liveModules: Set<Module> = [.memory, .cpu, .developer, .browsers]
        let wantsProcesses = processes.isEmpty || sampleTick % 3 == 0 || selection.map(liveModules.contains) == true
        Task(priority: .utility) { [weak self, sampler] in
            let sample = await sampler.read(includeProcesses: wantsProcesses)
            guard let self else { return }
            samplingInFlight = false
            guard timer != nil else { return }
            memory = sample.memory
            if let memory { memoryHistory.append(memory) }
            cpu = sample.cpu
            if let details = sample.processes {
                processes = details.samples
                processCPU = details.cpu
                processFacts = details.facts
                memoryGrowth = details.growth
                groups = details.groups
            }
            observationSample = sample.observation
            sampled = true
            updateRecommendations()
        }
    }

    func refreshAll() {
        refreshFast()
        guard !refreshInFlight else { return }
        refreshInFlight = true
        work.async { [weak self] in
            let p = PowerProbe.read()
            let s = SecurityProbe.read()
            let v = StorageProbe.volumes()
            Task { @MainActor in
                self?.refreshInFlight = false
                self?.power = p
                self?.security = s
                self?.volumes = v
                self?.updateRecommendations()
            }
        }
        refreshServices()
    }

    func refreshServices() {
        guard !serviceRefreshInFlight else { return }
        serviceRefreshInFlight = true
        let backend = backend
        let services = catalog.services
        let currentPlanner = planner()
        work.async { [weak self] in
            backend.invalidateCaches()
            var states: [String: ServiceState] = [:]
            var requests: [(operation: SystemOperation, risk: RiskLevel, service: ServiceEntry?)] = []
            for s in services {
                let domains = backend.serviceDomains(label: s.label)
                for domain in domains.isEmpty ? [.user] : domains {
                    requests.append((.disableService(label: s.label, domain: domain), s.risk, s))
                }
                if domains.isEmpty { states[s.label] = .absent; continue }
                let values: [Bool?] = domains.map { d -> Bool? in try? backend.isServiceDisabled(label: s.label, domain: d) }
                if values.contains(where: { $0 == nil }) { states[s.label] = .unknown }
                else if values.allSatisfy({ $0 == true }) { states[s.label] = .disabled }
                else if values.allSatisfy({ $0 == false }) { states[s.label] = .active }
                else { states[s.label] = .mixed }
            }
            var crashOff: [SystemOperation] = []
            for label in Catalog.crashReporting {
                for domain in backend.serviceDomains(label: label)
                where (try? backend.isServiceDisabled(label: label, domain: domain)) == true {
                    crashOff.append(.enableService(label: label, domain: domain))
                }
            }
            let crashServicesOff = crashOff
            var planner = currentPlanner
            if planner.context.sipEnabled == nil {
                let sip = SecurityProbe.sip()
                if sip != .unknown { planner.context.sipEnabled = sip == .enabled }
            }
            let preview = planner.plan(title: "", requests: requests, backend: backend)
            var availability: [String: ServiceAvailability] = [:]
            for step in preview.steps {
                guard case .disableService(let label, _) = step.operation else { continue }
                switch step.disposition {
                case .change:
                    availability[label] = .available
                case .alreadyApplied:
                    if availability[label] == nil { availability[label] = .alreadyDisabled }
                case .blocked(let reason):
                    if availability[label] == nil || availability[label] == .alreadyDisabled {
                        availability[label] = .blocked(reason)
                    }
                }
            }
            Task { @MainActor in
                self?.serviceRefreshInFlight = false
                self?.serviceStates = states
                self?.crashServicesOff = crashServicesOff
                self?.serviceAvailability = availability
                self?.updateRecommendations()
            }
        }
    }

    func updateRecommendations() {
        let topApps: [DiagnosticInput.AppUsage] = groups.prefix(10).compactMap { group in
            group.footprint.map { .init(name: group.name, footprintBytes: $0, processCount: group.processes.count) }
        }
        var d = DiagnosticInput(physicalMemory: info.physicalMemory, topApps: topApps)
        d.memoryPressure = memory?.pressure.rawValue
        d.swapUsed = memory?.swapUsed
        d.swapGrowthPerMinute = memoryHistory.swapGrowthPerMinute
        d.compressedBytes = memory?.compressed
        if let s = security {
            d.sipEnabled = s.sip == .unknown ? nil : s.sip == .enabled
            d.fileVaultEnabled = s.fileVault == .unknown ? nil : s.fileVault == .enabled
        }
        d.lowPowerMode = power?.lowPowerMode
        d.thermalState = power?.thermalState
        if let root = volumes.first(where: \.isRoot) {
            d.freeDiskBytes = root.availableForImportantUsage ?? root.available
            d.totalDiskBytes = root.total
        }
        d.crashServicesOff = crashServicesOff.count
        d.windowServerFootprint = GraphicsProbe.windowServer(in: processes)?.footprintBytes
        let updated = RecommendationEngine.evaluate(d)
        if updated != recommendations { recommendations = updated }
    }

    // MARK: Planejamento e execução

    var sipEnabled: Bool? {
        guard let s = security?.sip, s != .unknown else { return nil }
        return s == .enabled
    }

    func planner() -> OperationPlanner {
        OperationPlanner(validator: OperationValidator(pathPolicy: PathPolicy(home: NSHomeDirectory())),
                         context: SystemContext(macOS: info.macOS, sipEnabled: sipEnabled))
    }

    func plan(for profile: OptimizationProfile) async -> OperationPlan {
        let compiler = ProfileCompiler(catalog: catalog)
        let planner = planner()
        let backend = backend
        return await withCheckedContinuation { continuation in
            work.async {
                backend.invalidateCaches()
                continuation.resume(returning: compiler.plan(for: profile, with: planner, backend: backend))
            }
        }
    }

    func plan(disablingServices labels: [String], title: String) async -> OperationPlan {
        var p = OptimizationProfile(id: "selection", name: LocalizedText(ptBR: title, en: title),
                                    summary: LocalizedText(ptBR: "", en: ""), maximumRisk: .critical)
        p.disabledServices = labels
        return await plan(for: p)
    }

    /// Plano para operações avulsas (itens de segundo plano, extensões).
    func plan(_ operations: [SystemOperation], title: String) async -> OperationPlan {
        let planner = planner()
        let backend = backend
        return await withCheckedContinuation { continuation in
            work.async {
                backend.invalidateCaches()
                let requests = operations.map { (operation: $0, risk: RiskLevel.low, service: ServiceEntry?.none) }
                continuation.resume(returning: planner.plan(title: title, requests: requests, backend: backend))
            }
        }
    }

    /// Serviços do usuário que o DebloatCore desligou e que o macOS ligou de novo (por exemplo,
    /// depois de reiniciar ou atualizar). Executar o plano só desliga outra vez esses serviços.
    func profileGuardPlan() async -> OperationPlan {
        let planner = planner()
        let backend = backend
        let catalog = catalog
        let transactions = transactions
        return await withCheckedContinuation { continuation in
            work.async {
                backend.invalidateCaches()
                continuation.resume(returning: ProfileGuard.plan(transactions: transactions, catalog: catalog,
                                                                 planner: planner, backend: backend,
                                                                 includePreferences: true))
            }
        }
    }

    func planUninstall(path: String, identity: ApplicationIdentity, leftovers: [String] = [], title: String) async -> OperationPlan {
        let operation = SystemOperation.quarantineApplication(path: path, identity: identity)
        let planner = planner()
        let backend = backend
        return await withCheckedContinuation { continuation in
            work.async {
                var blocked: [SystemOperation: BlockReason] = [:]
                do {
                    try backend.quarantine.checkApplicationRemoval(at: path, identity: identity)
                } catch {
                    blocked[operation] = .invalid(String(describing: error))
                }
                let requests: [(operation: SystemOperation, risk: RiskLevel, service: ServiceEntry?)] =
                    [(operation, .medium, nil)] + leftovers.map { (SystemOperation.quarantine(path: $0), RiskLevel.low, nil) }
                continuation.resume(returning: planner.plan(title: title, requests: requests,
                                                             blockedOperations: blocked, backend: backend))
            }
        }
    }

    /// O que falta para o Mac voltar ao padrão da Apple, sem usar backup.
    func factoryDefaults(services: Bool, settings: Bool) async -> (request: FactoryDefaults.Request, plan: OperationPlan) {
        let planner = planner()
        let backend = backend
        let catalog = catalog
        let transactions = transactions
        return await withCheckedContinuation { continuation in
            work.async {
                backend.invalidateCaches()
                let request = FactoryDefaults.request(catalog: catalog, transactions: transactions, backend: backend,
                                                      services: services, settings: settings)
                let requests = request.operations.map { (operation: $0, risk: RiskLevel.low, service: ServiceEntry?.none) }
                continuation.resume(returning: (request, planner.plan(title: FactoryDefaults.transactionTitle.localized,
                                                                      requests: requests, backend: backend)))
            }
        }
    }

    /// O Mac voltou ao padrão: nenhum perfil está em vigor.
    func forgetActiveProfile() {
        activeProfileID = nil
        UserDefaults.standard.removeObject(forKey: "activeProfileID")
    }

    /// `recordingUnchanged` grava também um plano em que tudo já está como pedido, para o DebloatCore
    /// parar de cuidar desses itens.
    func apply(_ plan: OperationPlan, policy: FailurePolicy = .stopAndRollback, recordingUnchanged: Bool = false,
               completion: ((ExecutionReport?) -> Void)? = nil) {
        guard !isBusy, !plan.executable.isEmpty || (recordingUnchanged && !plan.skipped.isEmpty) else { completion?(nil); return }
        guard let journal else { lastError = L("Não foi possível abrir o diário de transações.", "Could not open the transaction journal."); completion?(nil); return }
        isBusy = true
        let executor = OperationExecutor(backend: backend, journal: journal, validator: planner().validator)
        work.async { [weak self] in
            let result = Result { try executor.apply(plan, policy: policy) }
            if case .success(let r) = result {
                SettingsRelauncher.relaunch(SettingsRelauncher.processes(for: r.transaction.entries.filter { $0.status == .verified }.map(\.operation)))
            }
            Task { @MainActor in
                guard let self else { return }
                self.isBusy = false
                switch result {
                case .success(let r):
                    if let failure = r.failed.first?.message {
                        self.lastError = failure
                    } else if r.transaction.state == .recoveryNeeded {
                        self.lastError = L("Esta mudança precisa de recuperação. Consulte o Histórico.",
                                           "This change needs recovery. See History.")
                    }
                    if r.transaction.state == .committed, plan.blocked.isEmpty, let id = plan.profileID, id != "selection" {
                        self.activeProfileID = id
                        UserDefaults.standard.set(id, forKey: "activeProfileID")
                    }
                case .failure(let e): self.lastError = String(describing: e)
                }
                self.reloadHistory()
                self.refreshServices()
                completion?(try? result.get())
            }
        }
    }

    func restore(_ t: ChangeTransaction, entries: Set<UUID>? = nil) {
        guard !isBusy, let journal else { return }
        let executor = OperationExecutor(backend: backend, journal: journal, validator: planner().validator)
        isBusy = true
        work.async { [weak self] in
            let result = Result { try executor.restore(transactionID: t.id, onlyEntries: entries) }
            if case .success(let r) = result {
                SettingsRelauncher.relaunch(SettingsRelauncher.processes(for: r.transaction.entries.filter { $0.status == .verified }.map(\.operation)))
            }
            Task { @MainActor in
                self?.isBusy = false
                if case .failure(let e) = result { self?.lastError = String(describing: e) }
                if case .success(let report) = result {
                    if !report.failed.isEmpty {
                        self?.lastError = L("Restauração parcial. Veja os detalhes no Histórico.", "Partial restore. See details in History.")
                    } else if entries == nil, let id = t.profileID, self?.activeProfileID == id {
                        // O perfil foi desfeito: deixa de ser o último aplicado.
                        self?.forgetActiveProfile()
                    }
                }
                self?.reloadHistory()
                self?.refreshServices()
            }
        }
    }

    func recoverInterrupted() {
        guard !isBusy, let journal else { return }
        isBusy = true
        let executor = OperationExecutor(backend: backend, journal: journal, validator: planner().validator)
        work.async { [weak self] in
            let result = Result {
                for t in journal.incompleteTransactions() { try executor.recoverInterrupted(t.id) }
                return journal.incompleteTransactions().count
            }
            Task { @MainActor in
                self?.isBusy = false
                if case .failure(let error) = result { self?.lastError = String(describing: error) }
                if case .success(let remaining) = result, remaining > 0 {
                    self?.lastError = L("Ainda há transações por recuperar. Consulte o Histórico.", "Transactions still need recovery. See History.")
                }
                self?.reloadHistory()
                self?.refreshServices()
            }
        }
    }

    /// Fecha (pedido normal de "Encerrar") apps sem uso há mais tempo que o escolhido. Desligado por padrão.
    private func autoQuitIdleApps() {
        let hours = UserDefaults.standard.double(forKey: Preferences.autoQuitIdleHours)
        guard hours > 0 else { quitAttempts.removeAll(); return }
        if UserDefaults.standard.bool(forKey: Preferences.autoQuitCriticalPressure),
           MemoryProbe.pressureLevel() != .critical { return }
        let exceptions = Set((UserDefaults.standard.string(forKey: Preferences.autoQuitExceptions) ?? "")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let running = Set(apps.map(\.processIdentifier))
        quitAttempts = quitAttempts.filter { running.contains($0.key) }
        let now = Date()
        for app in apps {
            guard let id = app.bundleIdentifier, app.processIdentifier != getpid(), !app.isActive, !app.isTerminated else { continue }
            guard !exceptions.contains(id.lowercased()), !AppThrottle.neverTouch.contains(id), !AppThrottle.terminals.contains(id),
                  app.bundleURL?.path.hasPrefix("/System/") != true,
                  AppThrottle.shared.mode(of: app.processIdentifier) != .frozen,
                  activity.idleTime(of: app, now: now) >= hours * 3600 else { continue }
            let attempt = quitAttempts[app.processIdentifier].flatMap { $0.launchedAt == app.launchDate ? $0 : nil }
            guard attempt.map({ $0.nextTry > now }) != true else { continue }
            let delay = app.terminate() ? 600 : min(600, (attempt?.delay ?? 30) * 2)
            quitAttempts[app.processIdentifier] = QuitAttempt(launchedAt: app.launchDate, nextTry: now.addingTimeInterval(delay), delay: delay)
        }
    }

    func reloadHistory() {
        let history = journal?.all()
        transactions = history?.transactions ?? []
        unreadableTransactions = history?.unreadable.count ?? 0
    }

    // MARK: Perfis do usuário

    static var userProfilesURL: URL { AppIdentity.supportDirectory().appendingPathComponent("Profiles", isDirectory: true) }
    var profileBackups: ProfileBackupStore {
        ProfileBackupStore(directory: AppIdentity.supportDirectory().appendingPathComponent("ProfileBackups", isDirectory: true),
                           catalog: catalog)
    }

    static func loadUserProfiles(catalog: Catalog) -> [OptimizationProfile] {
        let v = ProfileValidator(catalog: catalog)
        let files = (try? FileManager.default.contentsOfDirectory(at: userProfilesURL, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { try? v.importProfile(from: $0) }
    }

    func save(_ profile: OptimizationProfile, backupCurrent: Bool = false) throws {
        var p = profile
        guard !BuiltInProfiles.all(catalog).contains(where: { $0.id == p.id }) else { throw ProfileError.invalidID(p.id) }
        p.builtIn = false
        p.updatedAt = Date()
        let v = ProfileValidator(catalog: catalog)
        try v.validate(p)
        let destination = Self.userProfilesURL.appendingPathComponent("\(p.id).json")
        if FileManager.default.fileExists(atPath: destination.path) {
            let attributes = try destination.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey])
            guard attributes.isSymbolicLink == false, attributes.isRegularFile == true else {
                throw CocoaError(.fileReadInvalidFileName, userInfo: [NSURLErrorKey: destination])
            }
            let current = try v.importProfile(from: destination)
            guard current.id == p.id else { throw ProfileError.invalidID(current.id) }
            if backupCurrent { try profileBackups.save(current) }
            p.revision = current.revision < Int.max ? current.revision + 1 : current.revision
        }
        try FileManager.default.createDirectory(at: Self.userProfilesURL, withIntermediateDirectories: true)
        try v.export(p).write(to: destination, options: .atomic)
        profiles = BuiltInProfiles.all(catalog) + Self.loadUserProfiles(catalog: catalog)
    }

    func deleteUserProfile(_ p: OptimizationProfile) {
        guard !p.builtIn else { return }
        try? FileManager.default.removeItem(at: Self.userProfilesURL.appendingPathComponent("\(p.id).json"))
        profiles = BuiltInProfiles.all(catalog) + Self.loadUserProfiles(catalog: catalog)
    }
}

/// Keeps process inspection and the state of the sampling counters off the UI thread.
private actor SystemSampler {
    struct Processes: Sendable {
        let samples: [ProcessSample]
        let cpu: [Int32: Double]
        let facts: [ProcessFacts]
        let growth: [Int32: Double]
        let groups: [ProcessAnalysis.AppGroup]
    }

    struct Reading: Sendable {
        let memory: MemorySnapshot?
        let cpu: CPULoad?
        let processes: Processes?
        let observation: ObservationSample
    }

    private let cpuProbe = CPUProbe()
    private var cpuTracker = CPUUsageTracker()
    private var appTracker = CPUUsageTracker()
    private var growthTracker = MemoryGrowthTracker()
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    func read(includeProcesses: Bool) -> Reading {
        let memory = MemoryProbe.snapshot()
        let cpu = cpuProbe.sample()
        let samples = includeProcesses ? ProcessProbe.snapshot() : nil
        let own = samples?.first { $0.pid == ownPID } ?? ProcessProbe.sample(pid: ownPID)
        let uptime = ProcessInfo.processInfo.systemUptime
        let appCPU = appTracker.update(with: own.map { [$0] } ?? [], at: uptime)[ownPID]
        let processes = samples.map { samples in
            let usage = cpuTracker.update(with: samples, at: uptime)
            let facts = ProcessProbe.facts(samples, cpu: usage)
            return Processes(samples: samples, cpu: usage, facts: facts, growth: growthTracker.update(facts),
                             groups: ProcessAnalysis(processes: samples).groups)
        }
        let observation = ObservationSample(uptime: uptime, usedMemory: memory?.used, swap: memory?.swapUsed,
                                            memoryPressure: memory?.pressure.rawValue,
                                            appFootprint: own?.footprintBytes, appCPU: appCPU)
        return Reading(memory: memory, cpu: cpu, processes: processes, observation: observation)
    }
}

func formatBytes<T: BinaryInteger>(_ b: T) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .memory)
}

/// Disco e arquivos: mesma conta do Finder (1 GB = 1.000 MB). Memória usa `formatBytes`.
func formatFileSize<T: BinaryInteger>(_ b: T) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .file)
}
