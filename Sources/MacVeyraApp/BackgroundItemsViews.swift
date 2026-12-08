import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Apps de terceiros que iniciam sozinhos, com destaque para atualizadores. Desligar passa
/// pelo plano e pelo Histórico, como qualquer outra mudança.
struct BackgroundItemsTab: View {
    @EnvironmentObject private var model: AppModel
    @ViewState private var items: [BackgroundItem]?
    @ViewState private var disabled: [String: Bool] = [:]
    @ViewState private var revision = 0
    @ViewState private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Programas de outros apps que abrem junto com o Mac. Atualizadores (Google, Microsoft, Adobe, Zoom…) costumam ficar rodando o tempo todo; desligar não apaga nada e pode ser desfeito no Histórico.",
                       "Programs from other apps that start with your Mac. Updaters (Google, Microsoft, Adobe, Zoom…) tend to run all the time; turning them off deletes nothing and can be undone in History."))
                    .font(.callout).foregroundStyle(.secondary)
                if let items {
                    if items.isEmpty {
                        Label(L("Nenhum item de terceiros.", "No third-party items."), systemImage: "checkmark.circle").foregroundStyle(.green)
                    }
                    ForEach(items) { item in row(item) }
                } else {
                    ProgressView()
                }
                if let message { Text(message).font(.caption).foregroundStyle(.orange) }
            }
            .padding(20)
        }
        .task(id: revision) { await load() }
    }

    @ViewBuilder private func row(_ item: BackgroundItem) -> some View {
        let off = disabled[item.id] == true
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.friendlyName).font(.body.weight(.medium))
                    if item.isUpdater { badge(L("atualizador", "updater"), .blue) }
                    if item.programMissing { badge(L("sobra de app removido", "leftover"), .orange) }
                    if off { badge(L("desligado", "off"), .gray) }
                }
                Text(item.label).font(.caption.monospaced()).foregroundStyle(.secondary)
                Text(item.userCanDisable ? L("Roda na sua sessão", "Runs in your session")
                                         : L("Roda como sistema: desligar exige o componente administrativo (ainda não incluído)",
                                             "Runs as system: turning off needs the admin helper (not included yet)"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if item.userCanDisable {
                Button(off ? L("Ligar", "Turn on") : L("Desligar", "Turn off")) { toggle(item, off: !off) }
                    .disabled(model.isBusy)
            }
        }
        Divider()
    }

    private func badge(_ text: String, _ color: Color) -> some View {
        Text(text).font(.caption2).padding(.horizontal, 5).background(Capsule().fill(color.opacity(0.2)))
    }

    private func load() async {
        let backend = model.backend
        let (list, states) = await Task.detached(priority: .utility) { () -> ([BackgroundItem], [String: Bool]) in
            backend.invalidateCaches()
            let list = BackgroundItems.thirdParty()
            var states: [String: Bool] = [:]
            for i in list { states[i.id] = (try? backend.isServiceDisabled(label: i.label, domain: i.domain)) ?? nil }
            return (list, states)
        }.value
        items = list
        disabled = states
    }

    private func toggle(_ item: BackgroundItem, off: Bool) {
        Task {
            let op: SystemOperation = off ? .disableService(label: item.label, domain: item.domain) : .enableService(label: item.label, domain: item.domain)
            let plan = await model.plan([op], title: (off ? L("Desligar ", "Turn off ") : L("Ligar ", "Turn on ")) + item.friendlyName)
            guard !plan.executable.isEmpty else {
                message = plan.blocked.first?.explanation ?? L("Nada a mudar.", "Nothing to change.")
                return
            }
            model.apply(plan) { _ in
                message = L("Vale a partir do próximo login. O app continua funcionando; só não abre sozinho.",
                            "Takes effect at next login. The app still works; it just won't start on its own.")
                revision += 1
            }
        }
    }
}

struct ExtensionsTab: View {
    @EnvironmentObject private var model: AppModel
    @ViewState private var items: [AppExtension]?
    @ViewState private var revision = 0
    @ViewState private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Extensões que outros apps colocam no Finder, Safari, menu Compartilhar, widgets e Visualização Rápida. Desligar vale só para a sua conta e pode ser desfeito no Histórico.",
                       "Extensions other apps add to Finder, Safari, the Share menu, widgets and Quick Look. Turning one off only affects your account and can be undone in History."))
                    .font(.callout).foregroundStyle(.secondary)
                if let items {
                    if items.isEmpty { Text(L("Nenhuma extensão de terceiros.", "No third-party extensions.")).foregroundStyle(.secondary) }
                    ForEach(items) { e in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(e.containerApp ?? e.id) · \(e.kind.localized)").font(.body.weight(.medium))
                                Text(e.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(get: { e.election != .ignore }, set: { set(e, on: $0) }))
                                .toggleStyle(.switch).labelsHidden().disabled(model.isBusy)
                        }
                        Divider()
                    }
                } else {
                    ProgressView()
                }
                if let message { Text(message).font(.caption).foregroundStyle(.orange) }
            }
            .padding(20)
        }
        .task(id: revision) {
            items = await Task.detached(priority: .utility) { ExtensionProbe.list() }.value
        }
    }

    private func set(_ e: AppExtension, on: Bool) {
        Task {
            let plan = await model.plan([.setExtension(id: e.id, election: on ? .use : .ignore)],
                                        title: (on ? L("Ligar extensão ", "Turn on extension ") : L("Desligar extensão ", "Turn off extension ")) + (e.containerApp ?? e.id))
            guard !plan.executable.isEmpty else { message = plan.blocked.first?.explanation; revision += 1; return }
            model.apply(plan) { _ in revision += 1 }
        }
    }
}

struct OtherStartupTab: View {
    @ViewState private var items: [OtherStartupItem]?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Outros pontos onde programas podem iniciar sozinhos. Só leitura: confira se reconhece cada item. Os itens de login da Apple ficam em Ajustes do Sistema › Geral › Itens de Início.",
                       "Other places where programs can start on their own. Read-only: check that you recognize each item. Apple's login items live in System Settings › General › Login Items."))
                    .font(.callout).foregroundStyle(.secondary)
                if let items {
                    ForEach(OtherStartupItem.Category.allCases, id: \.self) { c in
                        let list = items.filter { $0.category == c }
                        if !list.isEmpty {
                            Card(title: "\(c.title.localized) (\(list.count))") {
                                ForEach(list) { i in
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(i.name)
                                        Text(i.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    ProgressView()
                }
                Button(L("Abrir Itens de Início", "Open Login Items")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
                }
            }
            .padding(20)
        }
        .task { items = await Task.detached(priority: .utility) { BackgroundItems.others() }.value }
    }
}
