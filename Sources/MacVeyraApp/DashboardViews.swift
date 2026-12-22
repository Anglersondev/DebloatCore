import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                overview
                updateNotice
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 120), spacing: 12), count: 4), spacing: 12) {
                    DashboardReading(kind: .memory)
                    DashboardReading(kind: .cpu)
                    DashboardReading(kind: .storage)
                    DashboardReading(kind: .energy)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 245), spacing: 12), count: 2), spacing: 12) {
                    DashboardServices()
                    Card(title: L("Perfil e alterações", "Profile and changes"), symbol: "slider.horizontal.3") {
                        let name = model.profiles.first { $0.id == model.activeProfileID }?.name.localized
                            ?? L("Nenhum aplicado", "None applied")
                        LabeledContent(L("Último perfil", "Last applied profile"), value: name)
                        if let last = model.transactions.first {
                            Text(last.title).font(.caption).foregroundStyle(.secondary)
                        }
                        Button(L("Ver histórico", "View history")) { model.selection = .history }.buttonStyle(.link)
                    }
                }
                RecommendationsList()
            }
            .padding(22)
            .frame(maxWidth: 1130)
            .frame(maxWidth: .infinity)
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(.teal)
                    .frame(width: 58, height: 58)
                    .background(.teal.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.info.hostName.isEmpty ? L("Seu Mac", "Your Mac") : model.info.hostName)
                        .font(.title.bold()).lineLimit(1).accessibilityAddTraits(.isHeader)
                    Text("\(model.info.chip)  ·  macOS \(model.info.macOS) (\(model.info.build))")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button { model.selection = .optimize } label: {
                    Label(L("Otimizar agora", "Optimize now"), systemImage: "bolt")
                }
                .buttonStyle(.borderedProminent)
                Button { model.selection = .storage } label: {
                    Label(L("Abrir armazenamento", "Open storage"), systemImage: "internaldrive")
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(LinearGradient(colors: [.teal.opacity(0.13), .teal.opacity(0.015)], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
        }
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.teal.opacity(0.18)) }
    }

    @ViewBuilder
    private var updateNotice: some View {
        let pending = model.sources.pendingNews.count
        let title: String? = {
            if case .newer(let release) = model.sources.releaseCheck {
                return L("DebloatCore \(release.version) disponível", "DebloatCore \(release.version) is available")
            }
            if pending == 1 { return L("1 fonte com novidades", "1 source project has updates") }
            if pending > 1 { return L("\(pending) fontes com novidades", "\(pending) source projects have updates") }
            return nil
        }()
        if let title {
            HStack {
                Label(title, systemImage: "bell.badge").font(.callout.weight(.medium))
                Spacer()
                Button(L("Ver atualizações", "View updates")) { model.selection = .updates }
                    .buttonStyle(.link)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct DashboardReading: View {
    enum Kind { case memory, cpu, storage, energy }

    @Environment(AppModel.self) private var model
    let kind: Kind

    private var destination: Module {
        switch kind {
        case .memory: return .memory
        case .cpu: return .cpu
        case .storage: return .storage
        case .energy: return .energy
        }
    }

    var body: some View {
        Button { model.selection = destination } label: { content }
            .buttonStyle(.plain)
            .help(L("Abrir \(destination.title)", "Open \(destination.title)"))
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .memory:
            if let m = model.memory {
                let pressure = MemoryPressureLevelText(raw: m.pressure.rawValue)
                reading(L("Memória", "Memory"), symbol: "memorychip", tint: pressure.color,
                        value: formatBytes(m.used), detail: L("Pressão \(pressure.text.lowercased())", "\(pressure.text) pressure"),
                        fraction: m.physical > 0 ? Double(m.used) / Double(m.physical) : nil)
            } else {
                reading(L("Memória", "Memory"), symbol: "memorychip", tint: .teal,
                        value: "—", detail: model.sampled ? unavailable : measuring)
            }
        case .cpu:
            reading("CPU", symbol: "cpu", tint: .blue, value: model.cpu.map { String(format: "%.0f%%", $0.total * 100) } ?? "—",
                    detail: model.cpu == nil ? measuring : L("Uso total", "Total usage"), fraction: model.cpu?.total)
        case .storage:
            let volume = model.volumes.first(where: \.isRoot)
            let available = volume.flatMap { $0.availableForImportantUsage ?? $0.available }
            let fraction = volume.flatMap { root in
                available.flatMap { root.total > 0 ? 1 - Double($0) / Double(root.total) : nil }
            }
            // Pouco espaço: o macOS precisa de folga para memória virtual e atualizações.
            let tint: Color = (fraction ?? 0) > 0.95 ? .red : (fraction ?? 0) > 0.9 ? .orange : .indigo
            reading(L("Disco", "Disk"), symbol: "internaldrive", tint: tint,
                    value: available.map { formatFileSize($0) } ?? "—",
                    detail: available == nil ? unavailable : L("Disponível", "Available"), fraction: fraction)
        case .energy:
            let charge = model.power?.percentage
            let thermal = model.power?.thermalState
            let detail = model.power?.hasBattery == false ? L("Sem bateria interna", "No internal battery") :
                (thermal.map { L("Temperatura: \(ThermalStateText(raw: $0).text.lowercased())", "Temperature: \(ThermalStateText(raw: $0).text.lowercased())") } ?? measuring)
            reading(L("Energia", "Energy"), symbol: model.power?.batterySymbol ?? "battery.75percent",
                    tint: (charge ?? 100) <= 20 && model.power?.hasBattery == true ? .red : .orange,
                    value: charge.map { "\($0)%" } ?? "—", detail: detail, fraction: charge.map { Double($0) / 100 })
        }
    }

    private var unavailable: String { L("Indisponível", "Unavailable") }
    private var measuring: String { L("Medindo…", "Measuring…") }

    private func reading(_ title: String, symbol: String, tint: Color, value: String, detail: String,
                         fraction: Double? = nil) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label(title, systemImage: symbol)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.semibold).monospacedDigit())
            Text(detail).font(.caption).lineLimit(2).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            ProgressView(value: max(0, min(1, fraction ?? 0)))
                .tint(tint)
                .opacity(fraction == nil ? 0 : 1)
                .accessibilityHidden(true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)) }
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

private struct DashboardServices: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Card(title: L("Serviços opcionais", "Optional services"), symbol: "square.stack.3d.down.right") {
            if model.serviceStates.isEmpty {
                LoadingOrEmpty(text: L("Verificando catálogo…", "Checking catalog…"))
            } else {
                let counts = model.serviceStates.values.reduce(into: (active: 0, disabled: 0)) { counts, state in
                    if state == .active { counts.active += 1 }
                    if state == .disabled { counts.disabled += 1 }
                }
                HStack(spacing: 18) {
                    Metric(label: L("Habilitados", "Enabled"), value: "\(counts.active)")
                    Metric(label: L("Desativados", "Disabled"), value: "\(counts.disabled)")
                }
                Button(L("Abrir Deep Debloat", "Open Deep Debloat")) { model.selection = .debloat }.buttonStyle(.link)
            }
        }
    }
}

struct RecommendationsList: View {
    @Environment(AppModel.self) var model

    var body: some View {
        Card(title: L("Recomendações", "Recommendations"), symbol: "lightbulb") {
            if model.recommendations.isEmpty {
                Text(model.sampled
                     ? L("Nenhuma recomendação para os dados disponíveis.", "No recommendations for the available readings.")
                     : L("Aguardando a primeira leitura do Mac…", "Waiting for the first readings from your Mac…"))
                    .foregroundStyle(.secondary)
            }
            ForEach(model.recommendations) { r in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(r.title.localized).fontWeight(.semibold)
                        Spacer()
                        RiskBadge(risk: r.risk)
                    }
                    Text(r.detail.localized).font(.callout).foregroundStyle(.secondary)
                    switch r.action {
                    case .openModule(let id):
                        if let m = Module(rawValue: id) {
                            Button(L("Abrir \(m.title)", "Open \(m.title)")) { model.selection = m }.buttonStyle(.link)
                        }
                    case .suggestProfile(let id):
                        if let p = model.profiles.first(where: { $0.id == id }) {
                            Button(L("Ver perfil \(p.name.localized)", "See \(p.name.localized) profile")) { model.selection = .profiles }
                                .buttonStyle(.link)
                        }
                    case .none:
                        EmptyView()
                    }
                }
                .padding(.vertical, 4)
                if r.id != model.recommendations.last?.id { Divider() }
            }
        }
    }
}

struct DiagnosisView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Leituras atuais", "Current readings"), symbol: "waveform.path.ecg") {
                    let unavailable = model.sampled ? L("Indisponível", "Unavailable") : L("Lendo…", "Reading…")
                    let disk = model.volumes.first(where: \.isRoot)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), alignment: .leading)], alignment: .leading) {
                        Metric(label: L("Pressão de memória", "Memory pressure"),
                               value: model.memory.map { MemoryPressureLevelText(raw: $0.pressure.rawValue).text } ?? unavailable)
                        Metric(label: L("Swap em uso", "Swap used"),
                               value: model.memory?.swapUsed.map { formatBytes($0) } ?? unavailable)
                        Metric(label: L("Espaço disponível", "Available storage"),
                               value: (disk?.availableForImportantUsage ?? disk?.available).map { formatFileSize($0) } ?? unavailable)
                    }
                    Button(L("Atualizar leituras", "Refresh readings")) { model.refreshAll() }
                }
                RecommendationsList()
            }
            .padding(20)
        }
    }
}

/// Fluxo Analisar → Recomendar → Ver o que muda → Autorizar → Aplicar → Verificar (seção 24).
struct OptimizeView: View {
    @Environment(AppModel.self) var model
    @ViewState private var selectedProfile = "balanced"
    @ViewState private var planBox: PlanBox?
    @ViewState private var planning = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Perfil", "Profile"), symbol: "slider.horizontal.3") {
                    Picker(L("Perfil", "Profile"), selection: $selectedProfile) {
                        ForEach(model.profiles.filter { $0.id != "custom" }) { p in Text(p.name.localized).tag(p.id) }
                        Text(L("Padrão do sistema", "System defaults")).tag("system-defaults")
                    }
                    if selectedProfile == "system-defaults" {
                        Text(L("Restaure os ajustes registrados pelo DebloatCore ao estado anterior a cada alteração.",
                               "Restore changes recorded by DebloatCore to the state before each change."))
                            .font(.callout).foregroundStyle(.secondary)
                        Button(L("Abrir Histórico e restauração", "Open History and restore")) { model.selection = .history }
                            .buttonStyle(.borderedProminent)
                    } else if let p = model.profiles.first(where: { $0.id == selectedProfile }) {
                        Text(p.summary.localized).font(.callout).foregroundStyle(.secondary)
                        Button(L("Ver o que muda", "Preview changes")) {
                            planning = true
                            Task {
                                planBox = PlanBox(plan: await model.plan(for: p))
                                planning = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.isBusy || planning)
                    }
                }
                RebootCheckCard()
                KeepProfileCard()
            }
            .padding(20)
        }
        .sheet(item: $planBox) { box in
            PlanPreview(plan: box.plan) { model.apply(box.plan) }
        }
    }
}

struct PlanBox: Identifiable {
    let id = UUID()
    let plan: OperationPlan
}
