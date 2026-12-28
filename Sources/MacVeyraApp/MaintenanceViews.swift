import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

struct MaintenanceCard: View {
    @ViewState private var running: Maintenance.Task?
    @ViewState private var done: [Maintenance.Task: String] = [:]

    var body: some View {
        Card(title: L("Manutenção", "Maintenance"), symbol: "wrench.and.screwdriver") {
            Text(L("Consertos rápidos que não pedem senha e não mexem nos seus arquivos.",
                   "Quick fixes that don't need a password and don't touch your files."))
                .font(.callout).foregroundStyle(.secondary)
            ForEach(Maintenance.Task.allCases) { task in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title.localized)
                        Text(task.detail.localized).font(.caption).foregroundStyle(.secondary)
                        if let r = done[task] { Text(r).font(.caption).foregroundStyle(.green) }
                    }
                    Spacer()
                    if running == task { ProgressView().controlSize(.small) }
                    Button(L("Fazer", "Run")) { run(task) }.disabled(running != nil)
                }
                Divider()
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Limpar o cache de DNS (sites que não abrem depois de mudar de rede)", "Flush the DNS cache (sites that won't load after changing networks)"))
                Text(L("Exige senha de administrador, então o DebloatCore não roda: copie e cole no Terminal.",
                       "Needs an administrator password, so DebloatCore doesn't run it: copy and paste it into Terminal."))
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text(Maintenance.dnsFlushCommand).font(.caption.monospaced()).textSelection(.enabled)
                    Button(L("Copiar", "Copy")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(Maintenance.dnsFlushCommand, forType: .string)
                    }.controlSize(.small)
                }
            }
        }
    }

    private func run(_ task: Maintenance.Task) {
        running = task
        Task {
            let error = await Task.detached(priority: .userInitiated) { () -> String? in
                do { try Maintenance.run(task); return nil } catch { return "\(error)" }
            }.value
            done[task] = error ?? L("Feito.", "Done.")
            running = nil
        }
    }
}

/// Navega pelas pastas mostrando o que ocupa espaço.
struct DiskAnalyzerCard: View {
    @ViewState private var path: [String] = []
    @ViewState private var entries: [DiskAnalyzer.Entry]?
    @ViewState private var loading = false
    @ViewState private var started = false
    @ViewState private var comparison: FolderComparison?

    private var current: String { path.last ?? NSHomeDirectory() }

    var body: some View {
        Card(title: L("O que ocupa espaço", "What's using space"), symbol: "chart.bar.doc.horizontal") {
            if !started {
                Text(L("Mede cada pasta da sua conta. Clique numa pasta para entrar nela.", "Measures each folder in your account. Click a folder to open it."))
                    .font(.callout).foregroundStyle(.secondary)
                Button(L("Analisar minha pasta pessoal", "Analyze my home folder")) { started = true; Task { await load() } }
            } else {
                HStack {
                    Button { path.removeLast(); Task { await load() } } label: { Image(systemName: "chevron.left") }
                        .disabled(path.isEmpty || loading)
                    Text(current.replacingOccurrences(of: NSHomeDirectory(), with: "~")).font(.caption.monospaced()).lineLimit(1)
                    Spacer()
                    if loading { ProgressView().controlSize(.small) }
                    Button { Task { await load(comparing: true) } } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(loading || entries == nil)
                        .help(L("Medir de novo e comparar", "Measure again and compare"))
                    Button { NSWorkspace.shared.open(URL(fileURLWithPath: current)) } label: { Image(systemName: "folder") }
                        .help(L("Abrir no Finder", "Open in Finder"))
                }
                if let comparison {
                    Text(L("Desde a análise anterior: \(signed(comparison.net))", "Since the previous scan: \(signed(comparison.net))")
                         + (comparison.missing.isEmpty ? "" : L(" · \(comparison.missing.count) item(ns) não aparecem mais", " · \(comparison.missing.count) item(s) no longer listed")))
                        .font(.callout.weight(.medium))
                }
                if let entries {
                    let top = max(entries.first?.bytes ?? 1, 1)
                    if entries.contains(where: \.isPartial) {
                        Text(L("Algumas pastas são grandes demais para medir por inteiro. O sinal > mostra o que já foi contado; entre na pasta para ver o resto.",
                               "Some folders are too large to measure in full. The > sign shows what was counted so far; open the folder to see the rest."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(entries.prefix(40)) { e in
                        Button {
                            guard e.isDirectory, !e.isCloud, !loading else { return }
                            path.append(e.path)
                            Task { await load() }
                        } label: {
                            HStack {
                                Image(systemName: e.isDirectory ? "folder.fill" : "doc").foregroundStyle(.secondary).frame(width: 18)
                                Text(e.name).lineLimit(1)
                                Spacer()
                                switch comparison?.changes[e.path] {
                                case .new: Text(L("novo", "new")).font(.caption).foregroundStyle(.orange)
                                case .delta(let n): Text(signed(n)).font(.caption.monospacedDigit()).foregroundStyle(n > 0 ? .orange : .green)
                                case nil: EmptyView()
                                }
                                GeometryReader { g in
                                    RoundedRectangle(cornerRadius: 3).fill(Color.accentColor.opacity(0.5))
                                        .frame(width: g.size.width * CGFloat(Double(e.bytes) / Double(top)))
                                }
                                .frame(width: 120, height: 8)
                                Text(e.isCloud ? L("na nuvem", "in the cloud") : (e.isPartial ? "> " : "") + formatFileSize(e.bytes))
                                    .monospacedDigit().frame(width: 90, alignment: .trailing)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func signed(_ bytes: Int64) -> String {
        bytes == 0 ? L("sem mudança", "no change") : (bytes > 0 ? "+" : "−") + formatFileSize(bytes.magnitude)
    }

    private func load(comparing: Bool = false) async {
        loading = true
        comparison = nil
        let folder = current
        let previous = comparing ? entries : nil
        let updated = await Task.detached(priority: .userInitiated) { DiskAnalyzer.children(of: folder) }.value
        if let previous {
            // Uma pasta medida pela metade não serve de comparação.
            let partial = Set((previous + updated).filter { $0.isPartial || $0.isCloud }.map(\.path))
            func sizes(_ list: [DiskAnalyzer.Entry]) -> [String: Int64] {
                Dictionary(list.filter { !partial.contains($0.path) }.map { ($0.path, $0.bytes) }, uniquingKeysWith: { a, _ in a })
            }
            comparison = FolderComparison(previous: sizes(previous), current: sizes(updated))
        }
        entries = updated
        loading = false
    }
}
