import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Apps abertos: memória, tempo sem uso e ações (núcleos de eficiência, congelar, fechar).
/// Ideias do AppWrangler (GPL) e GreenRAM, reimplementadas do zero.
struct OpenAppsCard: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Preferences.autoQuitIdleHours) private var autoQuitHours = 0.0
    @AppStorage(Preferences.autoQuitExceptions) private var exceptions = ""
    @AppStorage(Preferences.autoQuitCriticalPressure) private var criticalOnly = false
    @ViewState private var message: String?
    @ViewState private var tick = 0

    private struct Row: Identifiable {
        let app: NSRunningApplication
        let bytes: UInt64
        let idle: TimeInterval
        var id: Int32 { app.processIdentifier }
    }

    private var rows: [Row] {
        let byPath = Dictionary(model.groups.compactMap { g in g.bundlePath.map { ($0, g.footprint ?? 0) } }, uniquingKeysWith: +)
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .map { Row(app: $0, bytes: $0.bundleURL.flatMap { byPath[$0.path] } ?? 0, idle: model.activity.idleTime(of: $0)) }
            .sorted { $0.bytes > $1.bytes }
    }

    private func idleText(_ t: TimeInterval) -> String {
        if t < 60 { return L("em uso", "in use") }
        let f = DateComponentsFormatter()
        f.allowedUnits = t >= 3600 ? [.hour, .minute] : [.minute]
        f.unitsStyle = .abbreviated
        return L("sem uso há \(f.string(from: t) ?? "")", "idle for \(f.string(from: t) ?? "")")
    }

    var body: some View {
        let _ = tick
        Card(title: L("Apps abertos", "Open apps"), symbol: "square.stack") {
            Text(L("Núcleos de eficiência deixam o app mais lento e economizam energia. Congelar pausa o app por completo por até 30 minutos, ou até você voltar ao normal. Os dois são desfeitos ao fechar o DebloatCore.",
                   "Efficiency cores make the app slower and save energy. Freezing pauses the app completely for up to 30 minutes, or until you set it back to normal. Both are undone when DebloatCore quits."))
                .font(.callout).foregroundStyle(.secondary)
            if AppThrottle.shared.hasFrozenApps {
                Button(L("Voltar todos ao normal", "Set all back to normal")) { act { AppThrottle.shared.releaseAll() } }
            }
            ForEach(rows) { row in
                let mode = AppThrottle.shared.mode(of: row.id)
                HStack {
                    if let icon = row.app.icon { Image(nsImage: icon).resizable().frame(width: 22, height: 22) }
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(row.app.localizedName ?? "?")
                            if mode == .frozen { Text(L("congelado", "frozen")).font(.caption2).padding(.horizontal, 5).background(Capsule().fill(.blue.opacity(0.2))) }
                            if mode == .background { Text(L("eficiência", "efficiency")).font(.caption2).padding(.horizontal, 5).background(Capsule().fill(.green.opacity(0.2))) }
                        }
                        Text(idleText(row.idle)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(row.bytes > 0 ? formatBytes(row.bytes) : "—").monospacedDigit().foregroundStyle(.secondary)
                    Menu {
                        if mode == nil {
                            Button(L("Usar núcleos de eficiência", "Use efficiency cores")) { act { try AppThrottle.shared.apply(.background, to: row.app) } }
                            Button(L("Congelar", "Freeze")) { act { try AppThrottle.shared.apply(.frozen, to: row.app) } }
                        } else {
                            Button(L("Voltar ao normal", "Back to normal")) { act { AppThrottle.shared.release(pid: row.id) } }
                        }
                        Divider()
                        Button(L("Fechar", "Quit")) { act { AppThrottle.shared.release(pid: row.id); row.app.terminate() } }
                        Button(L("Nunca fechar sozinho", "Never quit automatically")) { addException(row.app.bundleIdentifier) }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).fixedSize()
                }
            }
            if let message { Text(message).font(.caption).foregroundStyle(.orange) }
            Divider()
            Picker(L("Fechar apps esquecidos", "Quit forgotten apps"), selection: $autoQuitHours) {
                Text(L("Nunca", "Never")).tag(0.0)
                ForEach([1, 3, 5, 10, 30], id: \.self) { minutes in
                    Text(L("Sem uso há \(minutes) min", "Idle for \(minutes) min")).tag(Double(minutes) / 60)
                }
                Text(L("Sem uso há 1 h", "Idle for 1 h")).tag(1.0)
                Text(L("Sem uso há 2 h", "Idle for 2 h")).tag(2.0)
                Text(L("Sem uso há 4 h", "Idle for 4 h")).tag(4.0)
                Text(L("Sem uso há 8 h", "Idle for 8 h")).tag(8.0)
            }
            Toggle(L("Só com pressão de memória crítica", "Only at critical memory pressure"), isOn: $criticalOnly)
                .disabled(autoQuitHours <= 0)
            Text(L("Só enquanto o DebloatCore está aberto. O app recebe o pedido normal de encerrar e pode perguntar se você quer salvar. Terminais e apps do macOS nunca são fechados.",
                   "Only while DebloatCore is open. The app gets the normal quit request and may ask you to save. Terminals and macOS apps are never quit."))
                .font(.caption).foregroundStyle(.secondary)
            if !exceptions.isEmpty {
                HStack {
                    Text(L("Nunca fechar: ", "Never quit: ") + exceptions.replacingOccurrences(of: ",", with: ", ")).font(.caption)
                    Button(L("Limpar", "Clear")) { exceptions = "" }.controlSize(.small)
                }
            }
        }
    }

    private func act(_ body: () throws -> Void) {
        do { try body(); message = nil } catch { message = "\(error)" }
        tick += 1
    }

    private func addException(_ id: String?) {
        guard let id, !id.isEmpty else { return }
        var set = exceptions.split(separator: ",").map(String.init)
        if !set.contains(id) { set.append(id) }
        exceptions = set.joined(separator: ",")
    }
}
