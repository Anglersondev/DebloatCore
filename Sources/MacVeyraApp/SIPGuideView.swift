import AppKit
import MacVeyraCore
import SwiftUI

/// Guia para desligar ou religar o SIP. Os passos só aparecem depois do aceite dos riscos.
/// O app nunca executa `csrutil`; o usuário digita o comando no modo de recuperação.
struct SIPGuideView: View {
    let direction: SIPGuide.Direction
    let blockedCount: Int
    @Environment(\.dismiss) private var dismiss
    @ViewState private var acknowledged = false
    @ViewState private var copied = false

    private var title: String {
        direction == .disable ? L("Liberar os itens que dependem do SIP", "Unlock items that require SIP off")
                              : L("Religar o SIP", "Turn SIP back on")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: direction == .disable ? "lock.open.trianglebadge.exclamationmark" : "lock.shield")
                .font(.title2.weight(.semibold))
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if direction == .disable {
                        Text(L("\(blockedCount) serviços estão bloqueados porque o SIP está ligado. Nenhum app consegue desligar o SIP com o Mac ligado normalmente: isso só é possível pelo modo de recuperação, seguindo os passos abaixo.",
                               "\(blockedCount) services are blocked because SIP is on. No app can turn SIP off while the Mac runs normally: it can only be done from Recovery, following the steps below."))
                        section(L("O que muda com o SIP desligado", "What changes with SIP off"), items: SIPGuide.risks, symbol: "exclamationmark.triangle.fill", tint: .orange)
                        Toggle(L("Entendo os riscos e quero ver os passos para desligar o SIP por minha conta.",
                                 "I understand the risks and want the steps to turn SIP off myself."), isOn: $acknowledged)
                            .toggleStyle(.checkbox)
                    } else {
                        Text(L("Religar o SIP devolve a proteção completa dos arquivos do macOS. Serviços que dependem do SIP desligado podem voltar a rodar depois do reinício.",
                               "Turning SIP back on restores full protection of macOS files. Services that require SIP off may run again after the restart."))
                    }
                    if direction == .enable || acknowledged {
                        stepsSection
                        section(L("Observações", "Notes"), items: SIPGuide.notes, symbol: "info.circle", tint: .secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Link(L("Documentação da Apple", "Apple documentation"), destination: SIPGuide.appleSupportURL)
                Spacer()
                Button(L("Fechar", "Close")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 560)
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Passos", "Steps")).font(.headline)
            ForEach(Array(SIPGuide.steps(direction).enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(i + 1).").monospacedDigit().foregroundStyle(.secondary)
                    Text(step.localized).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Text(SIPGuide.recoveryCommand(direction))
                    .font(.body.monospaced()).textSelection(.enabled)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
                Button(copied ? L("Copiado", "Copied") : L("Copiar comando", "Copy command")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(SIPGuide.recoveryCommand(direction), forType: .string)
                    copied = true
                }
                Text(L("Anote: a área de transferência não chega ao modo de recuperação.",
                       "Write it down: the clipboard doesn't carry over to Recovery."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func section(_ title: String, items: [LocalizedText], symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ForEach(items, id: \.self) { item in
                Label { Text(item.localized).fixedSize(horizontal: false, vertical: true) } icon: {
                    Image(systemName: symbol).foregroundStyle(tint)
                }
            }
        }
    }
}
