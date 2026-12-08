import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Liga/desliga o agente de login que reaplica o perfil ao iniciar a sessão.
struct KeepProfileCard: View {
    @EnvironmentObject var model: AppModel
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
