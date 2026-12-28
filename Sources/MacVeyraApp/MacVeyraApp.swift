import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Texto curto em pt-BR/inglês conforme o idioma do sistema.
func L(_ pt: String, _ en: String) -> String { LocalizedText(ptBR: pt, en: en).localized }

@main
@MainActor
struct MacVeyraApp: App {
    @ViewState private var launch: Result<AppModel, Error>
    @AppStorage(InterfaceLanguage.preferenceKey) private var language = InterfaceLanguage.system
    @AppStorage(Preferences.appearance) private var appearance = AppAppearance.system
    @AppStorage(Preferences.showMenuBarMonitor) private var showMenuBarMonitor = false

    init() {
        // Executável SwiftPM: garante ícone no Dock e janela em primeiro plano.
        NSApplication.shared.setActivationPolicy(.regular)
        UserDefaults.standard.register(defaults: [InterfaceLanguage.preferenceKey: InterfaceLanguage.system.rawValue,
                                                  Preferences.autoCheckSources: true])
        _launch = State(initialValue: Result { AppModel(catalog: try Catalog.loadBundled()) })
        // Apps congelados ou rebaixados só ficam assim enquanto o DebloatCore está aberto.
        AppThrottle.shared.releaseAll()
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            AppThrottle.shared.releaseAll()
        }
    }

    var body: some Scene {
        Window(AppIdentity.name, id: "main") {
            switch launch {
            case .success(let model):
                RootView()
                    .id(language)
                    .environment(\.locale, Locale(identifier: language.rawValue))
                    .environment(model)
                    .preferredColorScheme(appearance.colorScheme)
                    .frame(minWidth: 900, minHeight: 580)
            case .failure(let error):
                ContentUnavailableView(L("Catálogo indisponível", "Catalog unavailable"), systemImage: "exclamationmark.triangle",
                                       description: Text(String(describing: error)))
            }
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(L("Sobre o \(AppIdentity.name)", "About \(AppIdentity.name)")) { (try? launch.get())?.selection = .about }
            }
            CommandGroup(after: .toolbar) {
                Button(L("Atualizar dados", "Refresh data")) { (try? launch.get())?.refreshAll() }
                    .keyboardShortcut("r", modifiers: .command)
                Button(L("Voltar apps congelados ao normal", "Set frozen apps back to normal")) { AppThrottle.shared.releaseAll() }
            }
        }
        MenuBarExtra("DebloatCore", systemImage: "gauge.with.dots.needle.67percent", isInserted: $showMenuBarMonitor) {
            MenuBarMonitor()
                .preferredColorScheme(appearance.colorScheme)
                .environment(\.locale, Locale(identifier: language.rawValue))
        }
        .menuBarExtraStyle(.window)
    }
}

enum Module: String, CaseIterable, Identifiable, Hashable {
    case dashboard, diagnosis, optimize, memory, savings, cpu, debloat, ai, graphics, background, developer, browsers,
         storage, uninstaller, spotlight, energy, network, privacy, health, profiles, mobileconfig, benchmarks,
         lab, history, updates, settings, about

    var id: String { rawValue }
    static let startPages: [Module] = [.dashboard, .diagnosis, .optimize, .debloat, .profiles]

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .diagnosis: return L("Diagnóstico inteligente", "Smart diagnosis")
        case .optimize: return L("Otimizar agora", "Optimize now")
        case .memory: return L("Memória", "Memory")
        case .savings: return L("Economia de RAM", "RAM savings")
        case .cpu: return L("CPU e GPU", "CPU and GPU")
        case .debloat: return "Deep Debloat"
        case .ai: return "Apple Intelligence"
        case .graphics: return L("Interface e gráficos", "Interface and graphics")
        case .background: return L("Segundo plano", "Background items")
        case .developer: return L("Desenvolvedor", "Developer")
        case .browsers: return L("Navegadores", "Browsers")
        case .storage: return L("Armazenamento", "Storage")
        case .uninstaller: return L("Desinstalador", "Uninstaller")
        case .spotlight: return "Spotlight"
        case .energy: return L("Energia e bateria", "Energy and battery")
        case .network: return L("Rede", "Network")
        case .privacy: return L("Privacidade e segurança", "Privacy and security")
        case .health: return L("Saúde do sistema", "System health")
        case .profiles: return L("Perfis", "Profiles")
        case .mobileconfig: return "MobileConfig Studio"
        case .benchmarks: return "Benchmarks"
        case .lab: return L("Laboratório", "Lab")
        case .history: return L("Histórico e restauração", "History and restore")
        case .updates: return L("Atualizações", "Updates")
        case .settings: return L("Ajustes", "Settings")
        case .about: return L("Sobre", "About")
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.67percent"
        case .diagnosis: return "stethoscope"
        case .optimize: return "bolt.fill"
        case .memory: return "memorychip"
        case .savings: return "scalemass"
        case .cpu: return "cpu"
        case .debloat: return "square.stack.3d.down.right"
        case .ai: return "sparkles"
        case .graphics: return "macwindow.on.rectangle"
        case .background: return "gearshape.2"
        case .developer: return "hammer"
        case .browsers: return "globe"
        case .storage: return "internaldrive"
        case .uninstaller: return "trash"
        case .spotlight: return "magnifyingglass"
        case .energy: return "battery.75percent"
        case .network: return "network"
        case .privacy: return "lock.shield"
        case .health: return "heart.text.square"
        case .profiles: return "slider.horizontal.3"
        case .mobileconfig: return "doc.badge.gearshape"
        case .benchmarks: return "speedometer"
        case .lab: return "flask"
        case .history: return "clock.arrow.circlepath"
        case .updates: return "arrow.down.circle"
        case .settings: return "gearshape"
        case .about: return "info.circle"
        }
    }

    struct ModuleGroup: Identifiable {
        var id: String { title }
        var title: String
        var modules: [Module]
    }

    static var groups: [ModuleGroup] {
        [
            ModuleGroup(title: L("Visão geral", "Overview"), modules: [.dashboard, .diagnosis, .optimize]),
            ModuleGroup(title: L("Desempenho", "Performance"), modules: [.memory, .savings, .cpu, .graphics, .energy, .network]),
            ModuleGroup(title: L("Otimização", "Optimization"), modules: [.debloat, .ai, .background, .developer, .browsers, .spotlight]),
            ModuleGroup(title: L("Manutenção", "Maintenance"), modules: [.storage, .uninstaller, .health, .privacy]),
            ModuleGroup(title: L("Ferramentas", "Tools"), modules: [.profiles, .benchmarks, .lab, .history]),
            ModuleGroup(title: AppIdentity.name, modules: [.updates, .settings, .about]),
        ]
    }
}

struct RootView: View {
    @Environment(AppModel.self) var model
    @Environment(\.scenePhase) private var phase
    @AppStorage(Preferences.autoCheckSources) private var autoCheckSources = true

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { model.selection }, set: { model.selection = $0 })) {
                ForEach(Module.groups) { group in
                    Section(group.title) {
                        ForEach(group.modules) { m in
                            Label(m.title, systemImage: m.symbol)
                                .badge(m == .updates ? model.sources.badgeCount(macOS: model.currentMacOSLabel) : 0)
                                .tag(m)
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        } detail: {
            ModuleView(module: model.selection ?? .dashboard)
                .navigationTitle((model.selection ?? .dashboard).title)
        }
        .onAppear {
            if phase == .active { model.startSampling() }
            model.startAutoQuit()
            model.refreshAll()
        }
        .task(id: autoCheckSources) {
            await model.sources.monitor(currentMacOS: model.currentMacOSLabel, automatically: autoCheckSources)
        }
        .onDisappear { model.stopSampling() }
        .onChange(of: phase) { _, value in
            if value == .active { model.startSampling() } else { model.stopSampling() }
        }
        .onChange(of: model.selection) { _, module in
            if module == .savings { model.stopSampling() } else if phase == .active { model.startSampling() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { _ in model.stopSampling() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didDeminiaturizeNotification)) { _ in
            if phase == .active { model.startSampling() }
        }
        .alert(L("Uma transação exige recuperação", "A transaction needs recovery"),
               isPresented: Binding(get: { model.showInterruptedAlert },
                                    set: { model.showInterruptedAlert = $0 })) {
            Button(L("Recuperar transações", "Recover transactions")) { model.recoverInterrupted() }
            Button(L("Ver histórico", "View history")) { model.selection = .history }
            Button(L("Depois", "Later"), role: .cancel) {}
        } message: {
            Text(L("A recuperação compara o estado atual com o diário antes de tentar desfazer ou concluir a restauração.",
                   "Recovery compares the current state with the journal before attempting to roll back or finish a restore."))
        }
        .alert(L("Atenção", "Attention"), isPresented: Binding(get: { model.lastError != nil },
                                                                set: { if !$0 { model.lastError = nil } })) {
            Button("OK") { model.lastError = nil }
        } message: {
            Text(model.lastError ?? "")
        }
    }
}

struct ModuleView: View {
    let module: Module

    var body: some View {
        switch module {
        case .dashboard: DashboardView()
        case .diagnosis: DiagnosisView()
        case .optimize: OptimizeView()
        case .memory: MemoryView()
        case .savings: SavingsView()
        case .cpu: CPUView()
        case .debloat: DebloatView()
        case .ai, .mobileconfig: AIView()
        case .graphics: GraphicsView()
        case .background: PersistenceView()
        case .developer: DeveloperView()
        case .browsers: WorkloadView(kind: .browsers)
        case .storage: StorageView()
        case .uninstaller: UninstallerModule()
        case .spotlight: SpotlightView()
        case .energy: EnergyView()
        case .network: NetworkView()
        case .privacy: PrivacyView()
        case .health: SystemHealthView()
        case .profiles: ProfilesView()
        case .benchmarks: BenchmarkView()
        case .lab: LabView()
        case .history: HistoryView()
        case .updates: UpdatesView()
        case .settings: AppSettingsView()
        case .about: AboutView()
        }
    }
}

enum Preferences {
    static let appearance = "appearance"
    static let startPage = "startPage"
    static let backupBeforeEditing = "backupBeforeEditing"
    /// Horas sem uso para fechar apps sozinho (0 = desligado).
    static let autoQuitIdleHours = "autoQuitIdleHours"
    static let autoQuitCriticalPressure = "autoQuitCriticalPressure"
    /// Identificadores de apps que nunca são fechados sozinhos, separados por vírgula.
    static let autoQuitExceptions = "autoQuitExceptions"
    /// Procurar builds do DebloatCore e novidades dos projetos de referência.
    static let autoCheckSources = "autoCheckSources"
    static let showMenuBarMonitor = "showMenuBarMonitor"
}

enum AppAppearance: String, CaseIterable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: return L("Do sistema", "System")
        case .light: return L("Clara", "Light")
        case .dark: return L("Escura", "Dark")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct AppSettingsView: View {
    @AppStorage(InterfaceLanguage.preferenceKey) private var language = InterfaceLanguage.system
    @AppStorage(Preferences.appearance) private var appearance = AppAppearance.system
    @AppStorage(Preferences.startPage) private var startPage = Module.dashboard.rawValue
    @AppStorage(Preferences.backupBeforeEditing) private var backupBeforeEditing = true
    @AppStorage(Preferences.autoCheckSources) private var autoCheckSources = true
    @AppStorage(Preferences.showMenuBarMonitor) private var showMenuBarMonitor = false

    var body: some View {
        Form {
            Section(L("Aplicativo", "Application")) {
                Picker(L("Idioma", "App language"), selection: $language) {
                    ForEach(InterfaceLanguage.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                Picker(L("Aparência", "Appearance"), selection: $appearance) {
                    ForEach(AppAppearance.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                Picker(L("Tela inicial", "Start page"), selection: $startPage) {
                    ForEach(Module.startPages) { page in
                        Text(page.title).tag(page.rawValue)
                    }
                }
                Toggle(L("Mostrar monitor na barra de menus", "Show monitor in the menu bar"), isOn: $showMenuBarMonitor)
            }
            Section(L("Perfis", "Profiles")) {
                Toggle(L("Sugerir backup ao editar um perfil", "Suggest a backup when editing a profile"),
                       isOn: $backupBeforeEditing)
            }
            Section(L("Atualizações", "Updates")) {
                Toggle(L("Verificar atualizações automaticamente", "Check for updates automatically"),
                       isOn: $autoCheckSources)
                Text(L("Verifica ao abrir a janela e consulta as fontes a cada seis horas enquanto ela fica aberta.",
                       "Checks when the window opens and refreshes sources every six hours while it stays open."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
