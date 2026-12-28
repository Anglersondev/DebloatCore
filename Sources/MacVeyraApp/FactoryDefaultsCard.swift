import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Volta ao padrão do macOS sem backup nem Histórico (opção "Padrão do sistema" em Otimizar agora).
struct FactoryDefaultsCard: View {
    private struct Preview {
        let request: FactoryDefaults.Request
        let plan: OperationPlan
    }

    /// Aberto pelo Histórico: o botão que leva até lá não faz sentido.
    var inSheet = false
    @Environment(AppModel.self) private var model
    @ViewState private var services = true
    @ViewState private var settings = true
    @ViewState private var preview: Preview?
    @ViewState private var planBox: PlanBox?
    @ViewState private var checking = false
    @ViewState private var done: String?
    @ViewState private var copied: String?

    var body: some View {
        Card(title: L("Voltar ao padrão do macOS", "Go back to macOS defaults"), symbol: "arrow.counterclockwise.circle") {
            Text(L("Não precisa de backup. O DebloatCore compara este Mac com o padrão da Apple e devolve só o que o debloat muda. Seus arquivos, apps e contas não são tocados.",
                   "No backup needed. DebloatCore compares this Mac with Apple's defaults and puts back only what the debloat changes. Your files, apps and accounts are not touched."))
                .font(.callout).foregroundStyle(.secondary)
            Toggle(L("Religar os serviços do macOS", "Turn macOS services back on"), isOn: $services)
            Toggle(L("Voltar os ajustes do Finder, Dock, teclado e janelas", "Reset Finder, Dock, keyboard and window settings"), isOn: $settings)
            if OtherDebloatTool.isInstalled {
                VStack(alignment: .leading, spacing: 6) {
                    Label(L("O mac-os-debloat também está neste Mac e desliga os serviços de novo a cada poucos minutos. Rode antes o comando dele, que religa tudo e remove esse item:",
                            "mac-os-debloat is also on this Mac and turns services off again every few minutes. Run its command first, which turns everything back on and removes that item:"),
                          systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                    command(OtherDebloatTool.removalCommand)
                }
            }
            HStack {
                Button(L("Conferir este Mac", "Check this Mac")) { Task { await check() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(checking || model.isBusy || !(services || settings))
                if !inSheet { Button(L("Abrir Histórico", "Open History")) { model.selection = .history } }
                if checking || model.isBusy { ProgressView().controlSize(.small) }
            }
            if let preview { result(preview) }
            if let done { Label(done, systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout) }
            DisclosureGroup(L("O que não volta sem backup", "What can't come back without a backup")) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(FactoryDefaults.limits, id: \.self) { Text("• " + $0.localized).font(.caption) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onChange(of: services) { preview = nil }
        .onChange(of: settings) { preview = nil }
        .sheet(item: $planBox) { box in
            PlanPreview(plan: box.plan, applyTitle: L("Voltar ao padrão", "Restore defaults"), allowsNoChanges: true) { apply(box.plan) }
        }
    }

    @ViewBuilder private func result(_ preview: Preview) -> some View {
        Divider()
        if preview.request.isEmpty {
            Label(L("Nada a restaurar: o que o DebloatCore controla já está no padrão.", "Nothing to restore: what DebloatCore controls is already at defaults."),
                  systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        }
        if !preview.plan.steps.isEmpty {
            HStack {
                Text(L("\(preview.plan.executable.count) itens da sua conta fora do padrão.", "\(preview.plan.executable.count) items in your account differ from defaults."))
                Spacer()
                Button(L("Ver e restaurar…", "Review and restore…")) { planBox = PlanBox(plan: preview.plan) }
                    .disabled(model.isBusy)
            }
        }
        if let text = preview.request.systemCommand {
            Text(L("\(preview.request.systemServices.count) serviços do sistema estão desligados. Eles pedem a sua senha: copie o comando, cole no Terminal e confirme.",
                   "\(preview.request.systemServices.count) system services are off. They need your password: copy the command, paste it into Terminal and confirm."))
            command(text)
        }
    }

    private func command(_ text: String) -> some View {
        HStack {
            Text(text).font(.system(.caption, design: .monospaced)).lineLimit(2).textSelection(.enabled)
            Spacer()
            Button(copied == text ? L("Copiado", "Copied") : L("Copiar comando", "Copy command")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                copied = text
            }
            .controlSize(.small)
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
    }

    private func check() async {
        checking = true
        done = nil
        let (request, plan) = await model.factoryDefaults(services: services, settings: settings)
        preview = Preview(request: request, plan: plan)
        checking = false
    }

    private func apply(_ plan: OperationPlan) {
        model.apply(plan, policy: .continueOnFailure, recordingUnchanged: true) { report in
            guard let report else { return }
            if report.failed.isEmpty { model.forgetActiveProfile() }
            Task {
                await check()
                done = report.verified == 0
                    ? L("Pronto. O DebloatCore não desliga mais esses itens.", "Done. DebloatCore will no longer turn these items off.")
                    : L("\(report.verified) itens voltaram ao padrão. Reinicie o Mac para os serviços abrirem de novo. Dá para desfazer no Histórico.",
                         "\(report.verified) items are back to defaults. Restart the Mac so services start again. You can undo this in History.")
            }
        }
    }
}
