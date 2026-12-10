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
        switch status {
        case .installed, .requiresApproval: return true
        case .notInstalled, .unavailable: return false
        }
    }

    var body: some View {
        Card(title: L("Manter o perfil depois de reiniciar", "Keep the profile after restarting"), symbol: "arrow.clockwise.circle") {
            Text(L("Às vezes o macOS liga de novo alguns serviços ao reiniciar ou atualizar. Com isto ligado, o DebloatCore confere ao entrar na sua conta e desliga outra vez só o que você já tinha desligado. Tudo fica no Histórico e pode ser desfeito.",
                   "macOS sometimes turns some services back on after a restart or update. With this on, DebloatCore checks when you log in and turns off again only what you had already turned off. Everything goes to History and can be undone."))
                .font(.callout).foregroundStyle(.secondary)
            Toggle(L("Conferir ao entrar na conta", "Check at login"), isOn: Binding(get: { isOn }, set: { toggle($0) }))
                .toggleStyle(.switch)
                .disabled(working || status == .unavailable)
            if status == .requiresApproval {
                Label(L("Está desligado em Ajustes do Sistema › Itens de Início.",
                        "It is turned off in System Settings › Login Items."),
                      systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                Button(L("Abrir Itens de Início", "Open Login Items")) { LoginAgent.openLoginItemsSettings() }
            }
            if status == .unavailable {
                Label(L("Abra o DebloatCore pelo DebloatCore.app para usar isto.",
                        "Open DebloatCore from DebloatCore.app to use this."),
                      systemImage: "info.circle").foregroundStyle(.secondary).font(.callout)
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
                    try LoginAgent.install()
                    text = L("Ligado. Aparece como DebloatCore em Itens de Início.",
                             "On. It shows up as DebloatCore in Login Items.")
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
        Group {
            if compact {
                if !returned.isEmpty {
                    HStack {
                        Label(L("\(returned.count) serviço(s) que você desligou voltaram a ligar.",
                                "\(returned.count) service(s) you turned off came back on."),
                              systemImage: "arrow.uturn.backward.circle")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button(L("Desligar de novo", "Turn off again")) { reapply() }
                            .disabled(model.isBusy || checking)
                    }
                }
            } else {
                Card(title: L("Conferência depois de reiniciar", "Check after restart"), symbol: "checklist") {
                    Text(L("Confere se o macOS ligou de novo algum serviço que você desligou pelo DebloatCore.",
                           "Checks whether macOS turned back on any service you turned off with DebloatCore."))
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
                            Button(L("Desligar de novo", "Turn off again")) { reapply() }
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
                Text(L("Você ainda não desligou serviços pelo DebloatCore.", "You haven't turned off any services with DebloatCore yet."))
            } else {
                Text(L("\(plan.skipped.count) continuam desligados.", "\(plan.skipped.count) are still off."))
                if returned.isEmpty {
                    Label(L("Nada voltou a ligar.", "Nothing came back on."), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Label(L("O macOS ligou de novo \(returned.count):", "macOS turned \(returned.count) back on:"),
                          systemImage: "arrow.uturn.backward.circle")
                        .foregroundStyle(.orange)
                    ForEach(returned.prefix(10)) { step in
                        Text("• " + name(step)).font(.callout)
                    }
                    if returned.count > 10 {
                        Text(L("e mais \(returned.count - 10)", "and \(returned.count - 10) more")).font(.caption).foregroundStyle(.secondary)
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
        guard case .disableService(let label, _) = step.operation else { return step.operation.subjectKey }
        let service = model.catalog.service(label: label)
        return service?.summary?.localized ?? service?.shortName ?? label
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
