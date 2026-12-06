import AppKit
import MacVeyraCore
import SwiftUI

/// Texto curto em pt-BR/inglês conforme o idioma do sistema.
func L(_ pt: String, _ en: String) -> String { LocalizedText(ptBR: pt, en: en).localized }

@main
@MainActor
struct MacVeyraApp: App {
    @ViewState private var launch: Result<AppModel, Error>
    @AppStorage(InterfaceLanguage.preferenceKey) private var language = InterfaceLanguage.english

    init() {
        // Executável SwiftPM: garante ícone no Dock e janela em primeiro plano.
        NSApplication.shared.setActivationPolicy(.regular)
        UserDefaults.standard.register(defaults: [InterfaceLanguage.preferenceKey: InterfaceLanguage.english.rawValue])
        _launch = State(initialValue: Result { AppModel(catalog: try Catalog.loadBundled()) })
    }

    var body: some Scene {
        Window(AppIdentity.name, id: "main") {
            switch launch {
            case .success(let model):
                RootView()
                    .id(language)
                    .environment(\.locale, Locale(identifier: language.rawValue))
                    .environmentObject(model)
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
            }
        }
    }
}

enum Module: String, CaseIterable, Identifiable, Hashable {
    case dashboard, diagnosis, optimize, memory, cpu, debloat, ai, graphics, background, developer, browsers,
         storage, uninstaller, spotlight, energy, network, privacy, health, profiles, mobileconfig, benchmarks,
         lab, history, updates, settings, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .diagnosis: return L("Diagnóstico inteligente", "Smart diagnosis")
        case .optimize: return L("Otimizar agora", "Optimize now")
        case .memory: return L("Memória", "Memory")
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

    /// Módulos com implementação real nesta versão. Os demais mostram o estado
    /// honesto de desenvolvimento em vez de telas decorativas.
    var isImplemented: Bool {
        switch self {
        case .dashboard, .diagnosis, .optimize, .memory, .cpu, .debloat, .ai, .storage, .energy, .privacy,
             .profiles, .mobileconfig, .history, .about, .graphics, .spotlight, .network, .health,
             .background, .developer, .browsers, .benchmarks, .settings:
            return true
        default:
            return false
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
            ModuleGroup(title: L("Desempenho", "Performance"), modules: [.memory, .cpu, .graphics, .energy, .network]),
            ModuleGroup(title: L("Otimização", "Optimization"), modules: [.debloat, .ai, .background, .developer, .browsers, .spotlight]),
            ModuleGroup(title: L("Manutenção", "Maintenance"), modules: [.storage, .uninstaller, .health, .privacy]),
            ModuleGroup(title: L("Ferramentas", "Tools"), modules: [.profiles, .mobileconfig, .benchmarks, .lab, .history]),
            ModuleGroup(title: AppIdentity.name, modules: [.updates, .settings, .about]),
        ]
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selection) {
                ForEach(Module.groups) { group in
                    Section(group.title) {
                        ForEach(group.modules) { m in
                            Label(m.title, systemImage: m.symbol)
                                .foregroundStyle(m.isImplemented ? .primary : .secondary)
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
            model.refreshAll()
        }
        .onDisappear { model.stopSampling() }
        .onChange(of: phase) { _, value in
            if value == .active { model.startSampling() } else { model.stopSampling() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { _ in model.stopSampling() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didDeminiaturizeNotification)) { _ in
            if phase == .active { model.startSampling() }
        }
        .alert(L("Uma transação exige recuperação", "A transaction needs recovery"),
               isPresented: $model.showInterruptedAlert) {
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
        case .diagnosis, .optimize: OptimizeView()
        case .memory: MemoryView()
        case .cpu: CPUView()
        case .debloat: DebloatView()
        case .ai, .mobileconfig: AIView()
        case .graphics: GraphicsView()
        case .background: PersistenceView()
        case .developer: WorkloadView(kind: .developer)
        case .browsers: WorkloadView(kind: .browsers)
        case .storage: StorageView()
        case .spotlight: SpotlightView()
        case .energy: EnergyView()
        case .network: NetworkView()
        case .privacy: PrivacyView()
        case .health: SystemHealthView()
        case .profiles: ProfilesView()
        case .benchmarks: BenchmarkView()
        case .history: HistoryView()
        case .settings: LanguageSettingsView()
        case .about: AboutView()
        default: PendingModuleView(module: module)
        }
    }
}

struct LanguageSettingsView: View {
    @AppStorage(InterfaceLanguage.preferenceKey) private var language = InterfaceLanguage.english

    var body: some View {
        Form {
            Picker(L("Idioma do aplicativo", "App language"), selection: $language) {
                ForEach(InterfaceLanguage.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct PendingModuleView: View {
    let module: Module
    var body: some View {
        ContentUnavailableView {
            Label(module.title, systemImage: module.symbol)
        } description: {
            Text(L("Este módulo ainda está em desenvolvimento e não executa nenhuma ação nesta versão.",
                   "This module is still in development and performs no actions in this version."))
        }
    }
}
