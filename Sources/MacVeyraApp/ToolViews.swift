import AppKit
import MacVeyraCore
import SwiftUI
import UniformTypeIdentifiers

struct ProfilesView: View {
    @Environment(AppModel.self) var model
    @ViewState private var selectedID: String? = "balanced"
    @ViewState private var planBox: PlanBox?
    @ViewState private var planning = false
    @ViewState private var compareWith: String = "safe"
    @ViewState private var message: String?
    @ViewState private var editing: OptimizationProfile?
    @ViewState private var showBackups = false

    var selected: OptimizationProfile? { model.profiles.first { $0.id == selectedID } }

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 0) {
                List(selection: $selectedID) {
                    Section(L("Perfis do DebloatCore", "DebloatCore profiles")) {
                        ForEach(model.profiles.filter(\.builtIn)) { p in Text(p.name.localized).tag(p.id) }
                    }
                    Section(L("Meus perfis", "My profiles")) {
                        ForEach(model.profiles.filter { !$0.builtIn }) { p in Text(p.name.localized).tag(p.id) }
                    }
                }
                Divider()
                Button { showBackups = true } label: {
                    Label(L("Backups…", "Backups…"), systemImage: "clock.arrow.circlepath")
                }
                .padding(12)
            }
            .frame(minWidth: 240, maxWidth: 300)

            if let p = selected {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(p.name.localized).font(.title2.bold())
                        Text(p.summary.localized).foregroundStyle(.secondary)
                        HStack(spacing: 18) {
                            Metric(label: L("Serviços", "Services"), value: "\(p.disabledServices.count)")
                            Metric(label: L("Ajustes", "Settings"), value: "\(p.tweaks.count)")
                            Metric(label: L("Recursos de IA", "AI features"), value: "\(p.disabledAIFeatures.count)")
                            Metric(label: L("Risco máximo", "Max risk"), value: p.maximumRisk.title.localized)
                        }
                        let conflicts = ConflictDetector(catalog: model.catalog).conflicts(in: p, macOS: model.info.macOS)
                        if !conflicts.isEmpty {
                            Card(title: L("Conflitos e avisos", "Conflicts and warnings"), symbol: "exclamationmark.triangle") {
                                ForEach(conflicts, id: \.self) { Text($0.description).font(.caption) }
                            }
                        }
                        HStack {
                            Button(L("Ver o que muda", "Preview changes")) {
                                planning = true
                                Task {
                                    planBox = PlanBox(plan: await model.plan(for: p))
                                    planning = false
                                }
                            }
                            .buttonStyle(.borderedProminent).disabled(model.isBusy || planning)
                            Button(L("Duplicar e editar", "Duplicate and edit")) {
                                editing = p.duplicate(newID: "perfil-\(UUID().uuidString.lowercased())",
                                                      name: LocalizedText(ptBR: "\(p.name.ptBR) (cópia)", en: "\(p.name.en) (copy)"))
                            }
                            if !p.builtIn {
                                Button(L("Editar", "Edit")) { editing = p }
                                Button(L("Excluir", "Delete"), role: .destructive) { model.deleteUserProfile(p); selectedID = "balanced" }
                            }
                        }
                        HStack {
                            Button(L("Fazer backup do perfil", "Back up profile")) {
                                do {
                                    try model.profileBackups.save(p)
                                    message = L("Backup salvo neste Mac.", "Backup saved on this Mac.")
                                } catch { message = error.localizedDescription }
                            }
                            Button(L("Exportar…", "Export…")) { export(p) }
                            Button(L("Importar…", "Import…")) { importProfile() }
                        }
                        if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
                        Card(title: L("Comparar com", "Compare with"), symbol: "arrow.left.arrow.right") {
                            Picker("", selection: $compareWith) {
                                ForEach(model.profiles) { Text($0.name.localized).tag($0.id) }
                            }
                            if let other = model.profiles.first(where: { $0.id == compareWith }) {
                                let c = ProfileComparison(p, other)
                                Text(L("Só neste: \(c.servicesOnlyInA.count) serviços, \(c.tweaksOnlyInA.count) ajustes, \(c.aiOnlyInA.count) IA",
                                       "Only here: \(c.servicesOnlyInA.count) services, \(c.tweaksOnlyInA.count) settings, \(c.aiOnlyInA.count) AI"))
                                Text(L("Só no outro: \(c.servicesOnlyInB.count) serviços, \(c.tweaksOnlyInB.count) ajustes, \(c.aiOnlyInB.count) IA",
                                       "Only there: \(c.servicesOnlyInB.count) services, \(c.tweaksOnlyInB.count) settings, \(c.aiOnlyInB.count) AI"))
                            }
                        }
                        if let mc = ProfileCompiler(catalog: model.catalog).mobileConfigRequest(for: p) {
                            Text(L("Este perfil também tem \(mc.disabledAIFeatures.count + mc.tweaks.count) itens que só funcionam por perfil de configuração; gere o arquivo em MobileConfig Studio.",
                                   "This profile also has \(mc.disabledAIFeatures.count + mc.tweaks.count) items that only work through a configuration profile; build the file in MobileConfig Studio."))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(20)
                }
            } else {
                ContentUnavailableView(L("Escolha um perfil", "Choose a profile"), systemImage: "slider.horizontal.3")
            }
        }
        .sheet(item: $planBox) { box in PlanPreview(plan: box.plan) { model.apply(box.plan) } }
        .sheet(item: $editing) { p in
            let exists = model.profiles.contains { $0.id == p.id && !$0.builtIn }
            ProfileEditor(profile: p, offersBackup: exists) { edited, backup in
                try model.save(edited, backupCurrent: backup)
                selectedID = edited.id
                message = nil
            }
            .environment(model)
        }
        .sheet(isPresented: $showBackups) {
            ProfileBackupsView { profileID in
                selectedID = profileID
                message = L("Perfil restaurado a partir do backup.", "Profile restored from backup.")
            }
            .environment(model)
        }
    }

    func export(_ p: OptimizationProfile) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(p.id).json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try ProfileValidator(catalog: model.catalog).export(p).write(to: url, options: .atomic); message = L("Exportado.", "Exported.") }
        catch { message = String(describing: error) }
    }

    func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var p = try ProfileValidator(catalog: model.catalog).importProfile(from: url)
            if model.profiles.contains(where: { $0.id == p.id }) {
                p = p.duplicate(newID: "perfil-\(UUID().uuidString.lowercased())", name: p.name)
            }
            try model.save(p)
            selectedID = p.id
            message = L("Importado e validado.", "Imported and validated.")
        } catch { message = L("Perfil recusado: \(error)", "Profile rejected: \(error)") }
    }
}

struct ProfileBackupsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @ViewState private var backups: [ProfileBackup] = []
    @ViewState private var selectedID: UUID?
    @ViewState private var unreadableCount = 0
    @ViewState private var error: String?
    @ViewState private var confirmation = false
    let onRestore: (String) -> Void

    private var selected: ProfileBackup? { backups.first { $0.id == selectedID } }
    private var originalIsBuiltIn: Bool {
        model.profiles.contains { $0.id == selected?.profile.id && $0.builtIn }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Backups de perfis", "Profile backups")).font(.title2.bold())
            Text(L("Volte a uma versão anterior do perfil ou salve essa versão como cópia. Para desfazer ajustes já aplicados ao Mac, use Histórico e restauração.",
                   "Restore an earlier profile version or save it as a copy. Use History and restore to undo changes already applied to your Mac."))
                .foregroundStyle(.secondary)
            Button(L("Abrir Histórico e restauração", "Open History and restore")) {
                dismiss()
                model.selection = .history
            }
            .buttonStyle(.link)
            if backups.isEmpty {
                ContentUnavailableView(L("Nenhum backup disponível", "No backups available"),
                                       systemImage: "clock.arrow.circlepath")
                    .frame(maxWidth: .infinity, minHeight: 225)
            } else {
                List(backups, selection: $selectedID) { backup in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(backup.profile.name.localized).font(.headline)
                        HStack {
                            Text(L("Revisão \(backup.profile.revision)", "Revision \(backup.profile.revision)"))
                            Text(backup.savedAt, format: .dateTime.day().month().year().hour().minute().second())
                        }
                        .foregroundStyle(.secondary)
                    }
                    .tag(backup.id)
                }
                .frame(minHeight: 225)
            }
            if unreadableCount > 0 {
                Text(L("Backups indisponíveis: \(unreadableCount)", "Unavailable backups: \(unreadableCount)"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let error { Text(error).font(.callout).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button(L("Fechar", "Close")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("Restaurar como cópia", "Restore as copy")) {
                    if let selected { restore(selected, asCopy: true) }
                }.disabled(selected == nil)
                Button(L("Restaurar versão…", "Restore version…")) { confirmation = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(selected == nil || originalIsBuiltIn)
            }
        }
        .padding(20)
        .frame(minWidth: 630, minHeight: 420)
        .onAppear {
            do {
                let archive = try model.profileBackups.list()
                backups = archive.backups
                unreadableCount = archive.unreadableCount
                selectedID = backups.first?.id
            } catch { self.error = error.localizedDescription }
        }
        .confirmationDialog(L("Restaurar esta versão do perfil?", "Restore this profile version?"), isPresented: $confirmation) {
            Button(L("Restaurar perfil", "Restore profile")) {
                if let selected { restore(selected, asCopy: false) }
            }
        } message: {
            Text(L("Se houver uma versão atual, ela será salva como backup antes da restauração.",
                   "If a current version exists, DebloatCore backs it up before restoring."))
        }
    }

    private func restore(_ backup: ProfileBackup, asCopy: Bool) {
        var profile = backup.profile
        if asCopy {
            profile = profile.duplicate(newID: "perfil-\(UUID().uuidString.lowercased())",
                                        name: LocalizedText(ptBR: "\(profile.name.ptBR) (restaurado)",
                                                            en: "\(profile.name.en) (restored)"))
        }
        do {
            try model.save(profile, backupCurrent: !asCopy)
            onRestore(profile.id)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct ProfileEditor: View {
    @Environment(AppModel.self) var model
    @ViewState var profile: OptimizationProfile
    let offersBackup: Bool
    let onSave: (OptimizationProfile, Bool) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @ViewState private var search = ""
    @ViewState private var keepBackup = UserDefaults.standard.object(forKey: Preferences.backupBeforeEditing) as? Bool ?? true
    @ViewState private var saveError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(L("Nome", "Name"), text: Binding(get: { profile.name.localized },
                                                     set: { profile.name = LocalizedText(ptBR: $0, en: $0) }))
                .font(.title3)
            Picker(L("Risco máximo", "Max risk"), selection: $profile.maximumRisk) {
                ForEach(RiskLevel.allCases.filter { $0 != .critical }, id: \.self) { Text($0.title.localized).tag($0) }
            }
            TextField(L("Filtrar", "Filter"), text: $search)
            List {
                Section(L("Serviços a desativar", "Services to disable")) {
                    ForEach(model.catalog.services.filter {
                        $0.autoProfilesAllowed && $0.risk <= profile.maximumRisk
                            && (search.isEmpty || $0.label.localizedCaseInsensitiveContains(search))
                    }) { s in
                        Toggle(isOn: binding(for: s.label, in: \.disabledServices)) {
                            HStack { Text(s.summary?.localized ?? s.shortName).help(s.label); RiskBadge(risk: s.risk) }
                        }
                    }
                }
                Section(L("Ajustes", "Settings")) {
                    ForEach(model.catalog.tweaks.filter { search.isEmpty || $0.title.localized.localizedCaseInsensitiveContains(search) }) { t in
                        Toggle(t.title.localized, isOn: binding(for: t.id, in: \.tweaks))
                    }
                }
                Section("Apple Intelligence") {
                    ForEach(model.catalog.aiFeatures) { f in
                        Toggle(L("Desligar \(f.title.localized)", "Turn off \(f.title.localized)"), isOn: binding(for: f.id, in: \.disabledAIFeatures))
                    }
                }
            }
            .frame(minHeight: 380)
            if offersBackup {
                Toggle(L("Fazer backup da versão atual ao salvar", "Back up the current version when saving"),
                       isOn: $keepBackup)
            }
            if let saveError { Text(saveError).font(.callout).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button(L("Cancelar", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("Salvar", "Save")) {
                    // Itens acima do novo limite de risco saem do perfil ao salvar.
                    profile.disabledServices = profile.disabledServices.filter {
                        (model.catalog.service(label: $0)?.risk ?? .critical) <= profile.maximumRisk
                    }
                    do {
                        try onSave(profile, offersBackup && keepBackup)
                        dismiss()
                    } catch { saveError = String(describing: error) }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 620, minHeight: 600)
    }

    func binding(for id: String, in path: WritableKeyPath<OptimizationProfile, [String]>) -> Binding<Bool> {
        Binding(get: { profile[keyPath: path].contains(id) },
                set: { on in
                    if on { if !profile[keyPath: path].contains(id) { profile[keyPath: path].append(id) } }
                    else { profile[keyPath: path].removeAll { $0 == id } }
                })
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) var model
    @ViewState private var selectedID: UUID?
    @ViewState private var confirmRestore = false

    @ViewState private var showDefaults = false

    var selected: ChangeTransaction? { model.transactions.first { $0.id == selectedID } }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                Button { showDefaults = true } label: {
                    Label(L("Voltar ao padrão do macOS…", "Go back to macOS defaults…"), systemImage: "arrow.counterclockwise.circle")
                        .frame(maxWidth: .infinity)
                }
                .help(L("Funciona sem backup e sem itens no Histórico", "Works without a backup or History items"))
                .padding(10)
                Divider()
                List(model.transactions, selection: $selectedID) { t in
                    VStack(alignment: .leading) {
                        Text(t.title).lineLimit(1)
                        Text("\(t.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(stateText(t.state))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(t.id)
                }
                .safeAreaInset(edge: .bottom) {
                    if model.unreadableTransactions > 0 {
                        Label(L("\(model.unreadableTransactions) registro(s) não puderam ser lidos. Eles continuam guardados no Mac.",
                                "\(model.unreadableTransactions) record(s) couldn't be read. They are still stored on this Mac."),
                              systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange).padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.bar)
                    }
                }
                .overlay {
                    if model.transactions.isEmpty {
                        ContentUnavailableView(L("Nenhuma alteração ainda", "No changes yet"), systemImage: "clock",
                                               description: Text(L("Tudo que o DebloatCore alterar aparece aqui e pode ser desfeito.",
                                                                   "Everything DebloatCore changes shows up here and can be undone.")))
                    }
                }
            }
            .frame(minWidth: 260, maxWidth: 340, maxHeight: .infinity)

            if let t = selected {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t.title).font(.title2.bold())
                    Text("macOS \(t.macOSVersion) · \(t.entries.count) \(L("itens", "items"))").foregroundStyle(.secondary)
                    List(t.entries) { e in
                        HStack(alignment: .top) {
                            Label(statusText(e.status), systemImage: statusSymbol(e.status))
                                .font(.caption).foregroundStyle(statusColor(e.status))
                                .frame(width: 110, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                if let text = model.catalog.summary(of: e.operation) { Text(text.localized) }
                                Text(e.operation.displayCommand).font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary).textSelection(.enabled)
                                if let m = e.message { Text(m).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    HStack {
                        if t.state == .open || t.state == .recoveryNeeded {
                            Button(L("Revisar recuperação", "Review recovery")) { model.showInterruptedAlert = true }
                                .disabled(model.isBusy)
                        } else {
                            Button(L("Restaurar esta transação", "Restore this transaction")) { confirmRestore = true }
                                .disabled(t.restorableEntries.isEmpty || t.kind == .restore || model.isBusy)
                        }
                        Button(L("Exportar relatório…", "Export report…")) { exportReport() }
                    }
                }
                .padding(16)
                .confirmationDialog(L("Restaurar \(t.restorableEntries.count) itens ao estado anterior?", "Restore \(t.restorableEntries.count) items to their previous state?"),
                                    isPresented: $confirmRestore) {
                    Button(L("Restaurar", "Restore")) { model.restore(t) }
                }
            } else {
                ContentUnavailableView(L("Escolha uma transação", "Choose a transaction"), systemImage: "clock.arrow.circlepath")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .sheet(isPresented: $showDefaults) {
            VStack(alignment: .trailing, spacing: 12) {
                ScrollView { FactoryDefaultsCard(inSheet: true) }
                Button(L("Fechar", "Close")) { showDefaults = false }.keyboardShortcut(.cancelAction)
            }
            .padding(20)
            .frame(width: 640, height: 460)
        }
        .onAppear {
            if selectedID == nil {
                selectedID = model.transactions.first { $0.kind == .apply && !$0.restorableEntries.isEmpty }?.id
            }
        }
    }

    private func statusText(_ s: EntryStatus) -> String {
        switch s {
        case .pending: return L("Não confirmado", "Unconfirmed")
        case .applied: return L("Aplicado", "Applied")
        case .verified: return L("Feito", "Done")
        case .skipped: return L("Já estava", "Already set")
        case .failed: return L("Falhou", "Failed")
        case .restored: return L("Desfeito", "Undone")
        }
    }

    private func statusSymbol(_ s: EntryStatus) -> String {
        switch s {
        case .pending: return "questionmark.circle"
        case .applied, .verified: return "checkmark.circle.fill"
        case .skipped: return "minus.circle"
        case .failed: return "xmark.octagon.fill"
        case .restored: return "arrow.uturn.backward.circle"
        }
    }

    private func statusColor(_ s: EntryStatus) -> Color {
        switch s {
        case .applied, .verified: return .green
        case .failed: return .red
        case .pending: return .orange
        case .skipped, .restored: return .secondary
        }
    }

    func stateText(_ s: TransactionState) -> String {
        switch s {
        case .open: return L("interrompida", "interrupted")
        case .committed: return L("concluída", "completed")
        case .failed: return L("com falhas", "with failures")
        case .rolledBack: return L("desfeita", "rolled back")
        case .recoveryNeeded: return L("recuperação pendente", "recovery pending")
        }
    }

    func exportReport() {
        guard let data = try? model.journal?.exportReport() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "DebloatCore-historico.json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url { try? data.write(to: url, options: .atomic) }
    }
}

struct AboutView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().scaledToFit().frame(width: 88, height: 88)
                .accessibilityHidden(true)
            Text(AppIdentity.name).font(.largeTitle.bold())
            Text(AppIdentity.subtitle).font(.title3)
            Text(AppIdentity.slogan).italic().foregroundStyle(.secondary)
            Text(L("Versão \(AppIdentity.displayVersion)", "Version \(AppIdentity.displayVersion)"))
            Text(L("Desenvolvido por \(AppIdentity.developer)", "Developed by \(AppIdentity.developer)"))
            Link(L("Repositório e versões", "Repository and releases"), destination: AppIdentity.releasesURL)
            Button(L("Créditos aos projetos de referência", "Credits to the reference projects")) { model.selection = .updates }
                .buttonStyle(.link)
            Link(destination: AppIdentity.donationURL) {
                Label(L("Apoie o DebloatCore", "Support DebloatCore"), systemImage: "cup.and.saucer")
            }
            Text(L("Gratuito. Funciona localmente, sem telemetria e sem conexão obrigatória.",
                   "Free. Runs locally, with no telemetry and no required connection."))
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }
}
