import AppKit
import MacVeyraCore
import SwiftUI

struct BenchmarkView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @ViewState private var collecting = false
    @ViewState private var exportError: String?

    private var run: ObservationRun? { model.performanceRun }
    private var baseline: ObservationRun? { model.performanceBaseline }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card(title: L("Observação de desempenho", "Performance observation"), symbol: "speedometer") {
                    Text(L("Registre 60 segundos com a janela ativa. Use a mesma carga de trabalho antes e depois de testar um perfil.",
                           "Record 60 seconds with the window active. Use the same workload before and after trying a profile."))
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button(L("Iniciar observação", "Start observation")) { start() }.disabled(collecting)
                        if collecting { Button(L("Encerrar coleta", "Stop recording")) { collecting = false } }
                        if let run, run.summary != nil {
                            Button(L("Exportar JSON…", "Export JSON…")) { export(run) }.disabled(collecting)
                            if run.summary?.continuous == true, (run.summary?.duration ?? 0) >= 60 {
                                Button(L("Usar como referência", "Set as baseline")) { model.performanceBaseline = run }
                                    .disabled(collecting || baseline?.startedAt == run.startedAt)
                            }
                        }
                    }
                    if collecting {
                        if phase != .active {
                            Text(L("Coleta pausada enquanto a janela estiver inativa.",
                                   "Recording pauses while the window is inactive."))
                                .font(.caption).foregroundStyle(.secondary)
                        } else if let summary = run?.summary {
                            ProgressView(value: min(summary.duration, 60), total: 60) {
                                Text(L("Observação em andamento", "Recording in progress"))
                            }
                        } else {
                            ProgressView(L("Aguardando amostras…", "Waiting for samples…"))
                        }
                    }
                    if let exportError { Text(exportError).font(.caption).foregroundStyle(.red) }
                }
                if let summary = run?.summary {
                    Card(title: L("Observação atual", "Current observation"), symbol: "chart.bar") { metrics(summary) }
                }
                if let summary = baseline?.summary {
                    Card(title: L("Referência desta sessão", "Session baseline"), symbol: "clock.arrow.circlepath") {
                        metrics(summary)
                    }
                    if !collecting, let run, run.startedAt != baseline?.startedAt,
                       let current = run.summary, current.continuous, current.duration >= 60 {
                        Card(title: L("Comparação com a referência", "Change from baseline"), symbol: "chart.bar.xaxis") {
                            if let before = summary.peakMemory, let after = current.peakMemory {
                                LabeledContent(L("Pico de memória", "Peak memory"),
                                               value: String(format: "%+.1f MiB", (Double(after) - Double(before)) / 1_048_576))
                            }
                            if let before = summary.swapChangeBytes, let after = current.swapChangeBytes {
                                LabeledContent(L("Crescimento do swap", "Swap growth"),
                                               value: String(format: "%+.1f MiB", (after - before) / 1_048_576))
                            }
                            LabeledContent(L("Amostras com pressão elevada", "Samples with elevated pressure"),
                                           value: String(format: "%+d", current.pressureWarnings - summary.pressureWarnings))
                        }
                    }
                }
            }
            .padding(20)
        }
        .onChange(of: model.observationSample) { _, sample in
            guard collecting, let sample else { return }
            model.performanceRun?.append(sample)
            if let summary = run?.summary, summary.duration >= 60 { collecting = false }
        }
        .onDisappear { collecting = false }
    }

    private func metrics(_ summary: ObservationRun.Summary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(format: L("%.0f s · %d amostras", "%.0f s · %d samples"), summary.duration, summary.samples))
            if !summary.continuous {
                Text(L("A coleta teve pausas. Use a janela contínua para comparações de desempenho.",
                       "Recording had gaps. Use a continuous session for performance comparisons."))
                    .foregroundStyle(.secondary)
            }
            let unknown = L("Indisponível", "Unavailable")
            Metric(label: L("Memória usada, pico observado", "Peak observed memory"),
                   value: summary.peakMemory.map { formatBytes($0) } ?? unknown)
            Metric(label: L("Variação de swap", "Swap change"),
                   value: summary.swapChangeBytes.map { String(format: "%+.1f MiB", $0 / 1_048_576) } ?? unknown)
            Metric(label: L("DebloatCore, pico de footprint", "DebloatCore peak footprint"),
                   value: summary.peakAppFootprint.map { formatBytes($0) } ?? unknown)
            Metric(label: L("DebloatCore, média de CPU por núcleo lógico", "DebloatCore mean CPU, relative to one core"),
                   value: summary.meanAppCPU.map { String(format: "%.2f%%", $0) } ?? unknown)
            Text(L("Amostras com pressão elevada: \(summary.pressureWarnings)", "Samples with elevated pressure: \(summary.pressureWarnings)"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func start() {
        if baseline == nil, let run, let summary = run.summary, summary.continuous, summary.duration >= 60 {
            model.performanceBaseline = run
        }
        model.performanceRun = ObservationRun(macOS: model.info.macOS.description, build: model.info.build, machine: model.info.model)
        collecting = true
        exportError = nil
    }

    @MainActor
    private func export(_ run: ObservationRun) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "DebloatCore-observacao.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try run.report().write(to: url, options: .atomic)
            exportError = nil
        } catch { exportError = error.localizedDescription }
    }
}
