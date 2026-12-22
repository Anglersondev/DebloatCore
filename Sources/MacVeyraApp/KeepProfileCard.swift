import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Liga/desliga o agente de login que reaplica o perfil ao iniciar a sessão.
struct KeepProfileCard: View {
    @Environment(AppModel.self) var model
    @ViewState private var status = LoginAgent.status()
    @ViewState private var pending = 0
    @ViewState private var message: String?
    @ViewState private var working = false

    private var isOn: Bool {
        if case .notInstalled = status { return false }
        return true
    }

    var body: some View {
        Card(title: L("Manter o perfil depois de reiniciar", "Keep the profile after restarting"), symbol: "arrow.clockwise.circle") {
            Text(L("Às vezes o macOS liga de novo alguns serviços ao reiniciar ou atualizar. Com isto ligado, o DebloatCore confere ao entrar na sua conta e desliga outra vez só o que você já tinha desligado. Tudo fica no Histórico e pode ser desfeito.",
                   "macOS sometimes turns some services back on after a restart or update. With this on, DebloatCore checks when you log in and turns off again only what you had already turned off. Everything goes to History and can be undone."))
                .font(.callout).foregroundStyle(.secondary)
            Toggle(L("Conferir ao entrar na conta", "Check at login"), isOn: Binding(get: { isOn }, set: { toggle($0) }))
                .toggleStyle(.switch)
                .disabled(working)
            if case .broken = status {
                Label(L("O app mudou de lugar. Desligue e ligue de novo.", "The app was moved. Turn this off and on again."),
                      systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
            }
            if case .needsUpdate = status {
                Button(L("Atualizar item em segundo plano", "Update background item")) { toggle(true) }
                    .disabled(working)
            }
            Text(L("\(pending) serviços do usuário registrados. Itens do sistema e os bloqueados pelo SIP não entram.",
                   "\(pending) user services recorded. System items and SIP-blocked ones are not included."))
                .font(.caption).foregroundStyle(.secondary)
            if let message { Text(message).font(.caption) }
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        status = LoginAgent.status()
        pending = ProfileGuard.desiredDisabled(from: model.transactions).count
    }

    private func toggle(_ on: Bool) {
        working = true
        message = nil
        Task.detached {
            var text: String
            do {
                if on {
                    guard let helper = LoginAgent.bundledHelper() else {
                        throw BackendError.commandFailed(L("abra o DebloatCore pelo DebloatCore.app", "open DebloatCore from DebloatCore.app"))
                    }
                    try LoginAgent.install(helper: helper)
                    text = L("Ligado. O macOS pode avisar que um item de segundo plano foi adicionado.",
                             "On. macOS may notify you that a background item was added.")
                } else {
                    try LoginAgent.uninstall()
                    text = L("Desligado. O que já foi desligado continua assim.", "Off. What was already turned off stays off.")
                }
            } catch {
                text = "\(error)"
            }
            let result = text
            await MainActor.run {
                message = result
                working = false
                refresh()
                model.reloadHistory()
            }
        }
    }
}

/// Conferência depois de reiniciar: mostra quais serviços desligados pelo DebloatCore
/// o macOS ligou de novo e deixa desligá-los outra vez (tudo vai para o Histórico).
struct RebootCheckCard: View {
    /// Versão curta para o Deep Debloat: só aparece quando algo voltou a ligar.
    var compact = false
    @Environment(AppModel.self) var model
    @ViewState private var plan: OperationPlan?
    @ViewState private var checking = false

    private var returned: [PlannedStep] { plan?.executable ?? [] }

    var body: some View {
        // VStack em vez de Group: vazio, um Group não inicia o `.task` e o aviso nunca apareceria.
        VStack(spacing: 0) {
            if compact {
                if !returned.isEmpty {
                    HStack {
                        Label(L("\(returned.count) item(ns) que você desligou ou ajustou voltaram ao padrão.",
                                "\(returned.count) item(s) you turned off or changed went back to default."),
                              systemImage: "arrow.uturn.backward.circle")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button(L("Aplicar de novo", "Apply again")) { reapply() }
                            .disabled(model.isBusy || checking)
                    }
                }
            } else {
                Card(title: L("Conferência depois de reiniciar ou atualizar", "Check after restart or update"), symbol: "checklist") {
                    Text(L("Confere se o macOS ligou de novo algum serviço que você desligou ou desfez algum ajuste feito pelo DebloatCore. Atualizações do macOS costumam fazer isso.",
                           "Checks whether macOS turned back on a service you turned off or undid a setting you changed with DebloatCore. macOS updates often do this."))
                        .font(.callout).foregroundStyle(.secondary)
                    if let boot = Sysctl.bootDate() {
                        Text(L("Último reinício: ", "Last restart: ") + boot.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    content
                    HStack {
                        Button(L("Conferir de novo", "Check again")) { Task { await check() } }
                            .disabled(checking || model.isBusy)
                        if !returned.isEmpty {
                            Button(L("Aplicar de novo", "Apply again")) { reapply() }
                                .buttonStyle(.borderedProminent)
                                .disabled(model.isBusy || checking)
                        }
                        if checking { ProgressView().controlSize(.small) }
                    }
                }
            }
        }
        .task(id: model.transactions.count) { await check() }
    }

    @ViewBuilder private var content: some View {
        if let plan {
            if plan.steps.isEmpty {
                Text(L("Você ainda não desligou serviços nem mudou ajustes pelo DebloatCore.", "You haven't turned off services or changed settings with DebloatCore yet."))
            } else {
                Text(L("\(plan.skipped.count) continuam desligados.", "\(plan.skipped.count) are still off."))
                if returned.isEmpty {
                    Label(L("Nada voltou a ligar.", "Nothing came back on."), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Label(L("O macOS desfez \(returned.count):", "macOS undid \(returned.count):"),
                          systemImage: "arrow.uturn.backward.circle")
                        .foregroundStyle(.orange)
                    ForEach(returned.prefix(10)) { step in
                        Text("• " + name(step)).font(.callout)
                    }
                    if returned.count > 10 {
                        Text(L("e mais \(returned.count - 10)", "and \(returned.count - 10) more")).font(.caption).foregroundStyle(.secondary)
                    }
                    if returned.contains(where: { if case .setPreference = $0.operation { return true } else { return false } }) {
                        Text(L("Alguns ajustes só aparecem depois de reabrir o app afetado ou de sair e entrar na conta.",
                               "Some settings only show after reopening the affected app or logging out and back in."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !plan.blocked.isEmpty {
                    Text(L("\(plan.blocked.count) não podem ser conferidos agora (protegidos pelo SIP ou pelo macOS).",
                           "\(plan.blocked.count) can't be checked right now (protected by SIP or macOS)."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        } else {
            ProgressView().controlSize(.small)
        }
    }

    private func name(_ step: PlannedStep) -> String {
        switch step.operation {
        case .disableService(let label, _):
            let service = model.catalog.service(label: label)
            return service?.summary?.localized ?? service?.shortName ?? label
        case .setPreference(let target, let value):
            let tweak = model.catalog.tweaks.first { $0.changes.contains(.preference(target, value)) }
            return tweak?.title.localized ?? target.description
        default:
            return step.operation.subjectKey
        }
    }

    private func check() async {
        checking = true
        plan = await model.profileGuardPlan()
        checking = false
    }

    private func reapply() {
        guard let plan, !plan.executable.isEmpty else { return }
        model.apply(plan, policy: .continueOnFailure) { _ in
            Task { await check() }
        }
    }
}
