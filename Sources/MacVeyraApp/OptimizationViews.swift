import AppKit
import MacVeyraCore
import SwiftUI
import UniformTypeIdentifiers

struct DebloatView: View {
    private enum Filter: Hashable {
        case available, blocked, all
    }

    @Environment(AppModel.self) var model
    @ViewState private var category = "all"
    @ViewState private var filter = Filter.available
    @ViewState private var search = ""
    @ViewState private var selected = Set<String>()
    @ViewState private var inspectedID: String?
    @ViewState private var planBox: PlanBox?
    @ViewState private var planning = false
    @ViewState private var sipGuide: SIPGuide.Direction?

    private var matching: [ServiceEntry] {
        model.catalog.services.filter { service in
            (category == "all" || service.category == category)
                && (search.isEmpty || service.label.localizedCaseInsensitiveContains(search)
                    || service.summary?.localized.localizedCaseInsensitiveContains(search) == true)
        }
    }

    private func isAvailable(_ service: ServiceEntry) -> Bool {
        model.serviceAvailability[service.label] == .available
    }

    private func isBlocked(_ service: ServiceEntry) -> Bool {
        if case .blocked = model.serviceAvailability[service.label] { return true }
        return false
    }

    private var sipStatus: String {
        switch model.sipEnabled {
        case true?: return L("SIP ativo", "SIP on")
        case false?: return L("SIP desativado", "SIP off")
        case nil: return L("SIP não confirmado", "SIP unconfirmed")
        }
    }

    private func statusText(_ availability: AppModel.ServiceAvailability?) -> String {
        switch availability {
        case .available: return L("Pode aplicar", "Can apply")
        case .alreadyDisabled: return L("Já desativado", "Already disabled")
        case .blocked(let reason):
            switch reason {
            case .requiresSIPDisabled: return L("Bloqueado pelo SIP", "Blocked by SIP")
            case .unvalidatedRelease: return L("Validação pendente", "Validation pending")
            case .requiresPrivilege: return L("Exige privilégios", "Requires privileges")
            case .protectedService: return L("Serviço protegido", "Protected service")
            case .stateUnavailable: return L("Estado não confirmado", "Unconfirmed state")
            case .serviceMissing: return L("Ausente", "Not present")
            default: return L("Bloqueado", "Blocked")
            }
        case nil: return L("Verificando…", "Checking…")
        }
    }

    var body: some View {
        let inScope = matching
        let available = inScope.filter(isAvailable)
        let bulkSelectable = available.filter(\.autoProfilesAllowed)
        let blocked = inScope.filter(isBlocked)
        let services = filter == .available ? available : filter == .blocked ? blocked : inScope
        let selectedServices = model.catalog.services.filter { selected.contains($0.id) && isAvailable($0) }

        VStack(alignment: .leading, spacing: 12) {
            RebootCheckCard(compact: true)
            HStack {
                Label(sipStatus, systemImage: model.sipEnabled == false ? "lock.open" : "lock.shield")
                    .foregroundStyle(model.sipEnabled == false ? Color.orange : Color.secondary)
                    .font(.callout.weight(.semibold))
                if model.sipEnabled == false {
                    Button(L("Religar o SIP…", "Turn SIP back on…")) { sipGuide = .enable }
                        .font(.callout)
                } else {
                    Button(L("Liberar itens do SIP…", "Unlock SIP items…")) { sipGuide = .disable }
                        .font(.callout)
                        .help(L("Mostra como desligar o SIP pelo modo de recuperação, depois de aceitar os riscos.",
                                "Shows how to turn SIP off from Recovery, after you accept the risks."))
                }
                Spacer()
                Picker(L("Categoria", "Category"), selection: $category) {
                    Text(L("Todas as categorias", "All categories")).tag("all")
                    ForEach(model.catalog.serviceCategories) { entry in
                        Text(entry.title.localized).tag(entry.id)
                    }
                }
                .frame(maxWidth: 275)
            }
            if model.sipEnabled == false {
                Label(L("O SIP está desativado. Isso reduz a proteção de componentes do macOS.",
                        "SIP is off. This weakens protection for macOS components."), systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange)
            }
            Picker(L("Disponibilidade", "Availability"), selection: $filter) {
                Text(L("Pode aplicar (\(available.count))", "Can apply (\(available.count))")).tag(Filter.available)
                Text(L("Bloqueados (\(blocked.count))", "Blocked (\(blocked.count))")).tag(Filter.blocked)
                Text(L("Todos (\(inScope.count))", "All (\(inScope.count))")).tag(Filter.all)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Table(services, selection: $inspectedID) {
                TableColumn(L("Marcar", "Select")) { service in
                    let label = L("Marcar \(service.label)", "Select \(service.label)")
                    Toggle(label, isOn: Binding(
                        get: { selected.contains(service.id) && isAvailable(service) },
                        set: { checked in
                            if checked { selected.insert(service.id) } else { selected.remove(service.id) }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.checkbox)
                    .accessibilityLabel(label)
                    .disabled(!isAvailable(service) || planning)
                }.width(42)
                TableColumn(L("Serviço", "Service")) { service in
                    HStack(spacing: 6) {
                        if service.requiresSIPDisabled && model.sipEnabled != false {
                            Image(systemName: "lock.fill")
                                .foregroundStyle(.secondary)
                                .accessibilityLabel(L("Exige SIP desativado", "Requires SIP off"))
                        }
                        if let summary = service.summary {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(summary.localized)
                                Text(service.shortName).font(.caption).foregroundStyle(.secondary)
                            }
                        } else {
                            Text(service.shortName)
                        }
                    }
                    .help(service.label)
                }
                TableColumn(L("Risco", "Risk")) { service in RiskBadge(risk: service.risk) }.width(72)
                TableColumn(L("Situação", "Status")) { service in
                    let availability = model.serviceAvailability[service.label]
                    let status = statusText(availability)
                    if case .blocked(let reason) = availability {
                        Label(status, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                            .help(reason.description)
                    } else {
                        Text(status)
                    }
                }.width(min: 144, ideal: 184, max: 220)
            }
            .overlay {
                if model.serviceAvailability.isEmpty {
                    ProgressView(L("Verificando serviços…", "Checking services…"))
                } else if services.isEmpty && filter == .available && !blocked.isEmpty {
                    ContentUnavailableView {
                        Label(L("Nenhum serviço disponível aqui", "No services available here"), systemImage: "checklist")
                    } description: {
                        Text(L("Veja o motivo dos bloqueios ou revise um perfil em Otimizar agora.",
                               "See why services are blocked or review a profile in Optimize now."))
                    } actions: {
                        Button(L("Ver bloqueados", "Show blocked")) { filter = .blocked }
                        Button(L("Otimizar agora", "Optimize now")) { model.selection = .optimize }
                    }
                } else if services.isEmpty {
                    ContentUnavailableView(L("Nenhum serviço neste filtro", "No services match this filter"),
                                           systemImage: "magnifyingglass")
                }
            }

            if let inspected = services.first(where: { $0.id == inspectedID }) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(inspected.label).font(.caption.monospaced()).textSelection(.enabled)
                    if !inspected.autoProfilesAllowed {
                        Label(L("Seleção individual", "Individual selection"), systemImage: "hand.point.up.left")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if case .blocked(let reason) = model.serviceAvailability[inspected.label] {
                        Text(reason.description).font(.callout)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
            }
            HStack {
                Button(L("Marcar disponíveis", "Select available")) { selected.formUnion(bulkSelectable.map(\.id)) }
                    .disabled(bulkSelectable.isEmpty || filter == .blocked || planning)
                Button(L("Limpar", "Clear")) { selected.removeAll() }
                    .disabled(selectedServices.isEmpty || planning)
                Spacer()
                Button(L("Revisar seleção (\(selectedServices.count))", "Review selection (\(selectedServices.count))")) {
                    let labels = selectedServices.map(\.label)
                    planning = true
                    Task {
                        let title = L("Desativar serviços selecionados", "Disable selected services")
                        planBox = PlanBox(plan: await model.plan(disablingServices: labels, title: title))
                        planning = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedServices.isEmpty || model.isBusy || planning)
            }
        }
        .padding(14)
        .searchable(text: $search, prompt: L("Buscar serviço", "Search service"))
        .onChange(of: model.serviceAvailability) { _, current in
            selected.formIntersection(model.catalog.services.filter { current[$0.label] == .available }.map(\.id))
        }
        .sheet(item: $planBox) { box in PlanPreview(plan: box.plan) { model.apply(box.plan) } }
        .sheet(item: $sipGuide) { direction in
            SIPGuideView(direction: direction, blockedCount: sipBlockedCount)
        }
    }

    private var sipBlockedCount: Int {
        model.catalog.services.filter { service in
            if case .blocked(.requiresSIPDisabled) = model.serviceAvailability[service.label] { return true }
            return false
        }.count
    }
}

extension SIPGuide.Direction: Identifiable {
    public var id: String { rawValue }
}

/// Apple Intelligence profile controls + MobileConfig Studio (seção 10).
struct AIView: View {
    private enum Page: Hashable { case profile, models }

    @Environment(AppModel.self) var model
    @ViewState private var page = Page.profile
    @ViewState private var disabled = Set<String>()
    @ViewState private var tweaks = Set<String>()
    @ViewState private var name = AppIdentity.name
    @ViewState private var slug = "ai-off"
    @ViewState private var blockDownloads = false
    @ViewState private var output: MobileConfigOutput?
    @ViewState private var generatedRequest: MobileConfigRequest?
    @ViewState private var error: String?
    @ViewState private var showXML = false

    var builder: MobileConfigBuilder { MobileConfigBuilder(catalog: model.catalog, macOS: model.info.macOS) }
    var request: MobileConfigRequest {
        MobileConfigRequest(displayName: name, slug: slug, disabledAIFeatures: disabled,
                            tweaks: tweaks, blockModelDownloads: blockDownloads)
    }
    var currentOutput: MobileConfigOutput? { generatedRequest == request ? output : nil }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Picker(L("Ferramentas da Apple Intelligence", "Apple Intelligence tools"), selection: $page) {
                    Text(L("Perfil e restrições", "Profile and restrictions")).tag(Page.profile)
                    Text(L("Modelos baixados", "Downloaded models")).tag(Page.models)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if page == .models {
                    AIModelsCard(disabledFeatures: disabled)
                } else {
                    profileCards
                }
            }
            .padding(20)
        }
    }

    private var profileCards: some View {
        let availableFeatures = model.catalog.aiFeatures.filter { $0.isAvailable(on: model.info.macOS) }
        let retainedCount = availableFeatures.filter { !disabled.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: 14) {
                Text(L("Selecione os recursos que deseja restringir. O DebloatCore gera um perfil (.mobileconfig) localmente. Ao remover o perfil, o macOS deixa de gerenciar as restrições que vieram dele.",
                       "Select the features you want to restrict. DebloatCore builds the .mobileconfig profile locally. Removing the profile lifts the restrictions it delivered."))
                    .foregroundStyle(.secondary)
                Card(title: L("Recursos a restringir", "Features to restrict"), symbol: "sparkles") {
                    HStack {
                        Button(L("Selecionar tudo", "Select all")) {
                            disabled = Set(availableFeatures.map(\.id))
                        }
                        Button(L("Desmarcar tudo", "Deselect all")) { disabled.removeAll() }
                        Spacer()
                        if !disabled.isEmpty {
                            Text(L("\(retainedCount) sem restrição", "\(retainedCount) unrestricted"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    ForEach(model.catalog.aiFeatures) { f in
                        let available = f.isAvailable(on: model.info.macOS)
                        Toggle(isOn: Binding(get: { disabled.contains(f.id) },
                                             set: { if $0 { disabled.insert(f.id) } else { disabled.remove(f.id) } })) {
                            VStack(alignment: .leading) {
                                Text(L("Desligar \(f.title.localized)", "Turn off \(f.title.localized)"))
                                Text(available ? f.summary.localized : L("Requer macOS \(f.since.description)", "Requires macOS \(f.since.description)"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .disabled(!available)
                    }
                    Toggle(L("Tentar bloquear novos downloads de modelos (experimental)", "Attempt to block new model downloads (experimental)"),
                           isOn: $blockDownloads)
                    Text(L("Usa uma preferência não documentada pela Apple. O efeito sobre downloads ainda precisa de validação por versão e build do macOS.",
                           "Uses an undocumented Apple preference. Its effect on downloads still needs validation by macOS version and build."))
                        .font(.caption).foregroundStyle(.secondary)
                    Text(MobileConfigBuilder.downloadBlockMigration.localized)
                        .font(.caption).foregroundStyle(.secondary)
                }
                Card(title: L("Privacidade e restrições do perfil", "Privacy and profile restrictions"), symbol: "hand.raised") {
                    ForEach(model.catalog.tweaks.filter { $0.changes.contains { $0.needsConfigurationProfile } }) { t in
                        Toggle(isOn: Binding(get: { tweaks.contains(t.id) },
                                             set: { if $0 { tweaks.insert(t.id) } else { tweaks.remove(t.id) } })) {
                            VStack(alignment: .leading) {
                                Text(t.title.localized)
                                Text(t.summary.localized).font(.caption).foregroundStyle(.secondary)
                                if let c = t.caveat { Text(c.localized).font(.caption).foregroundStyle(.orange) }
                            }
                        }
                    }
                }
                Card(title: "MobileConfig Studio", symbol: "doc.badge.gearshape") {
                    TextField(L("Nome do perfil", "Profile name"), text: $name)
                    TextField(L("Identificador (letras, números, ponto, hífen)", "Identifier (letters, numbers, dot, hyphen)"), text: $slug)
                    Text("\(AppIdentity.profileIdentifierPrefix).\(slug)").font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    HStack {
                        Button(L("Gerar e validar", "Build and validate")) { build() }.buttonStyle(.borderedProminent)
                        Button(L("Salvar .mobileconfig…", "Save .mobileconfig…")) { save() }.disabled(currentOutput == nil)
                        Toggle(L("Ver XML", "Show XML"), isOn: $showXML).disabled(currentOutput == nil)
                    }
                    if let error { Text(error).foregroundStyle(.red) }
                    if let o = currentOutput {
                        let issues = MobileConfigValidator.validate(o.data)
                        Text(issues.isEmpty ? L("Perfil válido.", "Profile is valid.") : issues.map(\.description).joined(separator: "\n"))
                            .font(.caption).foregroundStyle(issues.contains { $0.severity == .error } ? .red : .secondary)
                        Text(L("Restrições: \(o.restrictions.count) · Domínios de preferências forçadas: \(o.forcedPreferences.count)",
                               "Restrictions: \(o.restrictions.count) · Forced preference domains: \(o.forcedPreferences.count)")).font(.caption)
                        ForEach(o.summary, id: \.self) { Text("• \($0)").font(.caption) }
                        ForEach(o.warnings, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                        if showXML {
                            ScrollView { Text(o.xml).font(.system(size: 11, design: .monospaced)).textSelection(.enabled) }
                                .frame(height: 260)
                        }
                    }
                    DisclosureGroup(L("Como instalar e o que esperar", "How to install and what to expect")) {
                        Text(MobileConfigBuilder.installInstructions.localized).font(.caption)
                        ForEach(ProfileDeployment.allCases, id: \.self) { d in
                            Text("• \(d.title.localized)").font(.caption)
                        }
                        Text(L("Algumas restrições da Apple só têm efeito em Macs supervisionados ou gerenciados por MDM. O DebloatCore não promete efeito em instalação manual sem validação real.",
                               "Some Apple restrictions only apply on supervised or MDM-managed Macs. DebloatCore doesn't promise effect on manual install without real validation."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
        }
    }

    func build() {
        error = nil
        do {
            let result = try builder.build(request)
            let errors = MobileConfigValidator.validate(result.data).filter { $0.severity == .error }
            guard errors.isEmpty else {
                output = nil
                error = errors.map(\.description).joined(separator: "\n")
                return
            }
            output = result
            generatedRequest = request
        } catch {
            output = nil
            self.error = String(describing: error)
        }
    }

    func save() {
        guard let o = currentOutput else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(slug).mobileconfig"
        panel.allowedContentTypes = [UTType(filenameExtension: "mobileconfig") ?? .xml]
        if panel.runModal() == .OK, let url = panel.url {
            do { try o.data.write(to: url, options: .atomic) } catch { self.error = error.localizedDescription }
        }
    }
}
