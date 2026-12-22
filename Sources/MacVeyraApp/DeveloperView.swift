import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Agentes de IA abertos, servidores MCP repetidos e prováveis vazamentos (ideias do Leftovers, MIT).
struct DeveloperView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text(L("Resumo", "Summary")).tag(0)
                Text(L("Todos os processos", "All processes")).tag(1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 360)
            .padding(.top, 12)
            if tab == 0 {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        AgentSessionsCard()
                        LeaksCard()
                    }
                    .padding(20)
                }
            } else {
                WorkloadView(kind: .developer)
            }
        }
    }
}

struct AgentSessionsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let sessions = LeakDetector.sessions(model.processFacts)
        let duplicated = LeakDetector.duplicatedToolServers(sessions)
        Card(title: L("Agentes de IA abertos", "Open AI agents"), symbol: "terminal") {
            if sessions.isEmpty {
                Text(model.sampled ? L("Nenhum Claude Code, Codex, Gemini CLI, Cursor Agent, Aider ou OpenCode aberto agora.",
                                       "No Claude Code, Codex, Gemini CLI, Cursor Agent, Aider or OpenCode running now.")
                                   : L("Lendo processos…", "Reading processes…"))
                    .foregroundStyle(.secondary)
            }
            ForEach(sessions) { s in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(s.kind.rawValue) · \(s.project)").font(.body.weight(.medium))
                        Text(L("\(s.members.count) processos", "\(s.members.count) processes")
                             + (s.toolServers.isEmpty ? "" : " · MCP: " + Set(s.toolServers.map(\.name)).sorted().joined(separator: ", ")))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(formatBytes(s.totalFootprint)).monospacedDigit()
                }
                Divider()
            }
            if !duplicated.isEmpty {
                Text(L("Servidores MCP repetidos", "Duplicated MCP servers")).font(.subheadline.weight(.semibold)).padding(.top, 4)
                Text(L("Cada sessão abre a própria cópia. Fechar as sessões antigas devolve essa memória.",
                       "Each session starts its own copy. Closing old sessions gives this memory back."))
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(duplicated) { d in
                    HStack {
                        Text(d.name)
                        Text(L("\(d.processCount) cópias em \(d.sessionCount) sessões", "\(d.processCount) copies in \(d.sessionCount) sessions"))
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(formatBytes(d.totalFootprint)).monospacedDigit()
                    }
                }
            }
        }
    }
}

struct LeaksCard: View {
    @Environment(AppModel.self) private var model
    @ViewState private var confirm: LeakFinding?
    @ViewState private var message: String?

    var body: some View {
        let findings = LeakDetector.findings(model.processFacts, growth: model.memoryGrowth,
                                             uid: getuid(), selfPID: getpid())
        Card(title: L("Prováveis vazamentos", "Likely leaks"), symbol: "drop.triangle") {
            Text(L("Processos esquecidos ou que seguram memória sem uso. Nada é encerrado sem você pedir; apps do macOS nunca aparecem aqui.",
                   "Forgotten processes or ones holding memory they don't use. Nothing is stopped unless you ask; macOS processes never show up here."))
                .font(.callout).foregroundStyle(.secondary)
            if findings.isEmpty {
                Label(model.sampled ? L("Nada suspeito agora.", "Nothing suspicious right now.") : L("Lendo processos…", "Reading processes…"),
                      systemImage: "checkmark.circle").foregroundStyle(.green)
            }
            ForEach(findings) { f in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(f.process.name)  (PID \(f.process.pid))").font(.body.weight(.medium))
                        Text(f.reason.explanation.localized).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(formatBytes(f.process.footprint)).monospacedDigit()
                    Button(L("Encerrar", "Quit")) { confirm = f }
                }
                Divider()
            }
            if let message { Text(message).font(.caption) }
        }
        .confirmationDialog(L("Encerrar \(confirm?.process.name ?? "")?", "Quit \(confirm?.process.name ?? "")?"),
                            isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            presenting: confirm) { f in
            Button(L("Encerrar", "Quit"), role: .destructive) { stop(f) }
        } message: { _ in
            Text(L("O processo recebe um pedido normal para fechar (como no Monitor de Atividade). Trabalho não salvo nele pode se perder.",
                   "The process gets a normal quit request (like Activity Monitor). Unsaved work in it may be lost."))
        }
    }

    private func stop(_ f: LeakFinding) {
        // Sem a hora de início não dá para saber se o número ainda é do mesmo processo.
        guard let started = model.processes.first(where: { $0.pid == f.process.pid })?.startTime else {
            message = L("\(f.process.name) já não está aberto.", "\(f.process.name) is no longer running.")
            return
        }
        do {
            try ProcessProbe.terminate(pid: f.process.pid, startedAt: started)
            message = L("Pedido de encerramento enviado para \(f.process.name).", "Quit request sent to \(f.process.name).")
        } catch {
            message = "\(error)"
        }
    }
}
