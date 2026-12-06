import AppKit
import Foundation
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Estado central do app. Coleta é sob demanda e só com a janela visível
/// (seção 37: sem monitoramento permanente obrigatório).
@MainActor
final class AppModel: ObservableObject {
    @Published var selection: Module? = .dashboard
    @Published var memory: MemorySnapshot?
    @Published var memoryHistory = MemoryHistory(capacity: 240)
    @Published var cpu: CPULoad?
    @Published var groups: [ProcessAnalysis.AppGroup] = []
    @Published var processCPU: [Int32: Double] = [:]
    @Published var processes: [ProcessSample] = []
    @Published var power: PowerStatus?
    @Published var security: SecurityStatus?
    @Published var volumes: [VolumeInfo] = []
    @Published var info: SystemInfo = SystemInfoProbe.read()
    @Published var serviceStates: [String: ServiceState] = [:]
    @Published var transactions: [ChangeTransaction] = []
    @Published var recommendations: [Recommendation] = []
    @Published var profiles: [OptimizationProfile] = []
    @Published var activeProfileID: String? = UserDefaults.standard.string(forKey: "activeProfileID")
    @Published var showInterruptedAlert = false
    @Published var lastError: String?
    @Published var isBusy = false

    enum ServiceState: Equatable { case active, disabled, absent, unknown }

    let catalog: Catalog
    let backend = LiveSystemBackend()
    let journal: TransactionJournal?
    private let cpuProbe = CPUProbe()
    private var cpuTracker = CPUUsageTracker()
    private var timer: Timer?
    private let pressureMonitor = MemoryPressureMonitor()
    private let work = DispatchQueue(label: "macveyra.probes", qos: .utility)

    init() {
        do { catalog = try Catalog.loadBundled() } catch {
            fatalError("Catálogo embutido inválido: \(error)")
        }
        journal = try? TransactionJournal.defaultJournal()
        profiles = BuiltInProfiles.all(catalog) + Self.loadUserProfiles(catalog: catalog)
        reloadHistory()
        showInterruptedAlert = !(journal?.incompleteTransactions().isEmpty ?? true)
        refreshAll()
        startSampling()
        pressureMonitor.start { [weak self] _ in
            Task { @MainActor in self?.refreshFast() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didHideNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.stopSampling() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didUnhideNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.startSampling() }
        }
    }

    // MARK: Coleta

    func startSampling() {
        timer?.invalidate()
        // Amostragem adaptativa: 3 s com o app ativo; o timer tolera atraso para economizar energia.
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshFast() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopSampling() {
        timer?.invalidate()
        timer = nil
    }

    func refreshFast() {
        let probe = cpuProbe
        work.async { [weak self] in
            let m = MemoryProbe.snapshot()
            let c = probe.sample()
            let procs = ProcessProbe.snapshot()
            Task { @MainActor in
                guard let self else { return }
                if let m { self.memory = m; self.memoryHistory.append(m) }
                self.cpu = c
                self.processes = procs
                self.processCPU = self.cpuTracker.update(with: procs)
                self.groups = ProcessAnalysis(processes: procs).groups
                self.updateRecommendations()
            }
        }
    }

    func refreshAll() {
        refreshFast()
        work.async { [weak self] in
            let p = PowerProbe.read()
            let s = SecurityProbe.read()
            let v = StorageProbe.volumes()
            Task { @MainActor in
                self?.power = p
                self?.security = s
                self?.volumes = v
                self?.updateRecommendations()
            }
        }
        refreshServices()
    }

    func refreshServices() {
        let backend = backend
        let services = catalog.services
        work.async { [weak self] in
            backend.invalidateCaches()
            var states: [String: ServiceState] = [:]
            for s in services {
                let domains = backend.serviceDomains(label: s.label)
                if domains.isEmpty { states[s.label] = .absent; continue }
                let values: [Bool?] = domains.map { d -> Bool? in try? backend.isServiceDisabled(label: s.label, domain: d) }
                if values.contains(where: { $0 == nil }) { states[s.label] = .unknown }
                else { states[s.label] = values.contains(true) ? .disabled : .active }
            }
            Task { @MainActor in
                self?.serviceStates = states
                self?.updateRecommendations()
            }
        }
    }

    func updateRecommendations() {
        var d = DiagnosticInput(physicalMemory: info.physicalMemory,
                                topApps: groups.prefix(10).map { .init(name: $0.name, footprintBytes: $0.footprint, processCount: $0.processes.count) })
        d.memoryPressure = memory?.pressure.rawValue
        d.swapUsed = memory?.swapUsed
        d.swapGrowthPerMinute = memoryHistory.swapGrowthPerMinute
        d.compressedBytes = memory?.compressed
        if !serviceStates.isEmpty {
            let active = catalog.services.filter { serviceStates[$0.label] == .active && $0.autoProfilesAllowed }
            d.activeOptionalServices = active.count
            d.aiServicesActive = active.filter { $0.category == "apple-intelligence" }.count
        }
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
        d.windowServerFootprint = groups.first { $0.name == "WindowServer" }?.footprint
        recommendations = RecommendationEngine.evaluate(d)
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

    func plan(for profile: OptimizationProfile) -> OperationPlan {
        planner().plan(title: profile.name.localized, profileID: profile.id,
                       requests: ProfileCompiler(catalog: catalog).operations(for: profile, backend: backend), backend: backend)
    }

    func plan(disablingServices labels: [String], title: String) -> OperationPlan {
        var p = OptimizationProfile(id: "selection", name: LocalizedText(ptBR: title, en: title),
                                    summary: LocalizedText(ptBR: "", en: ""), maximumRisk: .critical)
        p.disabledServices = labels
        return plan(for: p)
    }

    func apply(_ plan: OperationPlan) {
        guard let journal else { lastError = L("Não foi possível abrir o diário de transações.", "Could not open the transaction journal."); return }
        isBusy = true
        let executor = OperationExecutor(backend: backend, journal: journal, validator: planner().validator)
        work.async { [weak self] in
            let result = Result { try executor.apply(plan) }
            Task { @MainActor in
                guard let self else { return }
                self.isBusy = false
                switch result {
                case .success(let r):
                    if !r.failed.isEmpty {
                        self.lastError = L("\(r.failed.count) item(ns) falharam e a transação foi desfeita.",
                                           "\(r.failed.count) item(s) failed and the transaction was rolled back.")
                    }
                    if let id = plan.profileID, id != "selection" {
                        self.activeProfileID = id
                        UserDefaults.standard.set(id, forKey: "activeProfileID")
                    }
                case .failure(let e): self.lastError = String(describing: e)
                }
                self.reloadHistory()
                self.refreshServices()
            }
        }
    }

    func restore(_ t: ChangeTransaction, entries: Set<UUID>? = nil) {
        guard let journal else { return }
        let executor = OperationExecutor(backend: backend, journal: journal, validator: planner().validator)
        isBusy = true
        work.async { [weak self] in
            let result = Result { try executor.restore(transactionID: t.id, onlyEntries: entries) }
            Task { @MainActor in
                self?.isBusy = false
                if case .failure(let e) = result { self?.lastError = String(describing: e) }
                self?.reloadHistory()
                self?.refreshServices()
            }
        }
    }

    func recoverInterrupted() {
        guard let journal else { return }
        let executor = OperationExecutor(backend: backend, journal: journal, validator: planner().validator)
        for t in journal.incompleteTransactions() { _ = try? executor.recoverInterrupted(t.id) }
        reloadHistory()
        refreshServices()
    }

    func reloadHistory() {
        transactions = journal?.all().transactions ?? []
    }

    // MARK: Perfis do usuário

    static var userProfilesURL: URL { AppIdentity.supportDirectory().appendingPathComponent("Profiles", isDirectory: true) }

    static func loadUserProfiles(catalog: Catalog) -> [OptimizationProfile] {
        let v = ProfileValidator(catalog: catalog)
        let files = (try? FileManager.default.contentsOfDirectory(at: userProfilesURL, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { try? v.importProfile(Data(contentsOf: $0)) }
    }

    func save(_ profile: OptimizationProfile) throws {
        var p = profile
        p.builtIn = false
        p.updatedAt = Date()
        let v = ProfileValidator(catalog: catalog)
        try v.validate(p)
        try FileManager.default.createDirectory(at: Self.userProfilesURL, withIntermediateDirectories: true)
        try v.export(p).write(to: Self.userProfilesURL.appendingPathComponent("\(p.id).json"), options: .atomic)
        profiles = BuiltInProfiles.all(catalog) + Self.loadUserProfiles(catalog: catalog)
    }

    func deleteUserProfile(_ p: OptimizationProfile) {
        guard !p.builtIn else { return }
        try? FileManager.default.removeItem(at: Self.userProfilesURL.appendingPathComponent("\(p.id).json"))
        profiles = BuiltInProfiles.all(catalog) + Self.loadUserProfiles(catalog: catalog)
    }
}

func formatBytes<T: BinaryInteger>(_ b: T) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .memory)
}
