import AppKit
import MacVeyraCore
import SwiftUI

/// Texto curto em pt-BR/inglês conforme o idioma do sistema.
func L(_ pt: String, _ en: String) -> String { LocalizedText(ptBR: pt, en: en).localized }

@main
struct MacVeyraApp: App {
    @StateObject private var model = AppModel()

    init() {
        // Executável SwiftPM: garante ícone no Dock e janela em primeiro plano.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup(AppIdentity.name) {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 980, minHeight: 640)
                .onAppear { NSApp.activate(ignoringOtherApps: true) }
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(L("Sobre o MacVeyra", "About MacVeyra")) { model.selection = .about }
            }
            CommandGroup(after: .toolbar) {
                Button(L("Atualizar dados", "Refresh data")) { model.refreshAll() }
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
        case .about: return L("Sobre e créditos", "About")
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
             .profiles, .mobileconfig, .history, .about:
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

    static let groups: [ModuleGroup] = [
        ModuleGroup(title: L("Visão geral", "Overview"), modules: [.dashboard, .diagnosis, .optimize]),
        ModuleGroup(title: L("Desempenho", "Performance"), modules: [.memory, .cpu, .graphics, .energy, .network]),
        ModuleGroup(title: L("Otimização", "Optimization"), modules: [.debloat, .ai, .background, .developer, .browsers, .spotlight]),
        ModuleGroup(title: L("Manutenção", "Maintenance"), modules: [.storage, .uninstaller, .health, .privacy]),
        ModuleGroup(title: L("Ferramentas", "Tools"), modules: [.profiles, .mobileconfig, .benchmarks, .lab, .history]),
        ModuleGroup(title: AppIdentity.name, modules: [.updates, .settings, .about]),
    ]
}

struct RootView: View {
    @EnvironmentObject var model: AppModel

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
        .alert(L("Uma otimização foi interrompida", "An optimization was interrupted"),
               isPresented: $model.showInterruptedAlert) {
            Button(L("Desfazer o que foi aplicado", "Undo what was applied")) { model.recoverInterrupted() }
            Button(L("Ver histórico", "View history")) { model.selection = .history }
            Button(L("Depois", "Later"), role: .cancel) {}
        } message: {
            Text(L("O MacVeyra foi fechado no meio de uma transação. Você pode desfazer os itens registrados com segurança.",
                   "MacVeyra quit in the middle of a transaction. You can safely undo the recorded items."))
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
        case .storage: StorageView()
        case .energy: EnergyView()
        case .privacy: PrivacyView()
        case .profiles: ProfilesView()
        case .history: HistoryView()
        case .about: AboutView()
        default: PendingModuleView(module: module)
        }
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
