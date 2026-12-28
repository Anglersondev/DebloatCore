import AppKit
import MacVeyraCore
import MacVeyraSystem
import SwiftUI

/// Mostra se o debloat economiza memória neste Mac. Enquanto a tela está aberta, a coleta normal do app
/// para: só há uma leitura leve a cada 10 s, e as medições acontecem quando a pessoa pede.
struct SavingsView: View {
    private enum Slot { case without, with }

    @Environment(AppModel.self) private var model
    @ViewState private var record = SavingsRecord.load()
    @ViewState private var measuring: Slot?
    @ViewState private var message: String?
    @ViewState private var estimates: [(name: String, value: SavingsEstimate)]?
    @ViewState private var estimating = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SavingsNowCard()
                measurements
                if let comparison = record.comparison { SavingsResultCard(comparison: comparison) }
                estimateCard
            }
            .padding(20)
        }
    }

    private var measurements: some View {
        Card(title: L("Medir antes e depois", "Measure before and after"), symbol: "scalemass") {
            Text(L("1. Meça sem o debloat. 2. Aplique o perfil e reinicie o Mac. 3. Espere uns 10 minutos, com os mesmos apps abertos, e meça com o debloat.",
                   "1. Measure without the debloat. 2. Apply the profile and restart the Mac. 3. Wait about 10 minutes, with the same apps open, and measure with the debloat."))
                .font(.callout).foregroundStyle(.secondary)
            Text(L("Já aplicou o debloat? Faça primeiro a medição com ele. Para medir sem ele, volte ao padrão do macOS em Otimizar agora e reinicie.",
                   "Already debloated? Take that measurement first. To measure without it, go back to macOS defaults in Optimize now and restart."))
                .font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 12) {
                slot(.without, title: L("Sem debloat", "Without debloat"), value: record.without)
                slot(.with, title: L("Com debloat", "With debloat"), value: record.with)
            }
            HStack {
                Text(L("As medições ficam só neste Mac e continuam aqui depois de reiniciar.", "Measurements stay on this Mac and are kept after a restart."))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L("Apagar medições", "Clear measurements")) { save(SavingsRecord()) }
                    .disabled(measuring != nil || record == SavingsRecord())
            }
            if let message { Text(message).font(.callout).foregroundStyle(.red) }
        }
    }

    private func slot(_ slot: Slot, title: String, value: SavingsSnapshot?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            if let value {
                Text(formatBytes(value.used)).font(.title2.weight(.semibold).monospacedDigit())
                Text(L("usados no Mac todo", "used across the Mac")).font(.caption).foregroundStyle(.secondary)
                if let services = value.services, let total = value.servicesTotal {
                    Text(L("\(services.count) serviços opcionais abertos: \(formatBytes(total))", "\(services.count) optional services running: \(formatBytes(total))"))
                        .font(.caption)
                }
                Text(value.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            } else {
                Text("—").font(.title2.weight(.semibold))
                Text(L("Ainda não medido", "Not measured yet")).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Button(value == nil ? L("Medir agora", "Measure now") : L("Medir de novo", "Measure again")) { measure(slot) }
                    .disabled(measuring != nil)
                if measuring == slot { ProgressView().controlSize(.small) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }

    private var estimateCard: some View {
        Card(title: L("Quanto cada perfil pode liberar", "How much each profile could free"), symbol: "wand.and.stars") {
            Text(L("Soma a memória que ocupam agora os serviços que cada perfil consegue desligar. Nada é alterado. É o máximo esperado: o macOS pode abrir outros processos no lugar.",
                   "Adds up the memory now used by the services each profile can turn off. Nothing is changed. It's the most you can expect: macOS may start other processes instead."))
                .font(.callout).foregroundStyle(.secondary)
            if let estimates {
                ForEach(estimates, id: \.name) { item in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name)
                            Text(detail(item.value)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(item.value.running == 0 ? L("nada a liberar", "nothing to free") : L("até \(formatBytes(item.value.bytes))", "up to \(formatBytes(item.value.bytes))"))
                            .monospacedDigit()
                    }
                }
            }
            HStack {
                Button(estimates == nil ? L("Calcular", "Estimate") : L("Calcular de novo", "Estimate again")) { estimate() }.disabled(estimating)
                if estimating { ProgressView().controlSize(.small) }
            }
        }
    }

    private func detail(_ e: SavingsEstimate) -> String {
        var parts: [String] = []
        if e.running > 0 { parts.append(L("\(e.running) serviços abertos", "\(e.running) running services")) }
        if e.alreadyOff > 0 { parts.append(L("\(e.alreadyOff) já desligados", "\(e.alreadyOff) already off")) }
        if e.blockedBytes > 0 { parts.append(L("\(formatBytes(e.blockedBytes)) em serviços bloqueados (SIP ou proteção)", "\(formatBytes(e.blockedBytes)) in blocked services (SIP or protection)")) }
        return parts.joined(separator: " · ")
    }

    private func measure(_ slot: Slot) {
        measuring = slot
        message = nil
        let catalog = model.catalog, backend = model.backend
        Task {
            let result = await Task.detached(priority: .utility) {
                Result { try SavingsProbe.measure(catalog: catalog, backend: backend) }
            }.value
            switch result {
            case .success(let snapshot):
                var updated = record
                if slot == .without { updated.without = snapshot } else { updated.with = snapshot }
                save(updated)
            case .failure(let error): message = error.localizedDescription
            }
            measuring = nil
        }
    }

    private func save(_ value: SavingsRecord) {
        do { try value.save(); record = value; message = nil } catch { message = error.localizedDescription }
    }

    private func estimate() {
        estimating = true
        message = nil
        let catalog = model.catalog
        let profiles = model.profiles.filter { !$0.disabledServices.isEmpty }
        Task {
            let services = await Task.detached(priority: .utility) { SavingsProbe.services(catalog: catalog) }.value
            if let services {
                var out: [(name: String, value: SavingsEstimate)] = []
                for p in profiles { out.append((p.name.localized, SavingsEstimate(plan: await model.plan(for: p), services: services))) }
                estimates = out
            } else {
                message = L("Não foi possível medir os serviços agora. Tente de novo.", "Could not measure the services right now. Try again.")
            }
            estimating = false
        }
    }
}

/// Leitura ao vivo e o custo do próprio painel.
private struct SavingsNowCard: View {
    @Environment(\.scenePhase) private var phase
    @ViewState private var memory: MemorySnapshot?
    @ViewState private var cost: (cpu: Double, footprint: UInt64)?

    var body: some View {
        Card(title: L("Agora", "Now"), symbol: "memorychip") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading) {
                Metric(label: L("Memória usada", "Memory used"), value: memory.map { formatBytes($0.used) } ?? "—")
                Metric(label: L("Pressão", "Pressure"), value: memory.map { MemoryPressureLevelText(raw: $0.pressure.rawValue).text } ?? "—")
                Metric(label: "Swap", value: memory?.swapUsed.map { formatBytes($0) } ?? "—")
                Metric(label: L("CPU do DebloatCore", "DebloatCore CPU"), value: cost.map { String(format: "%.1f%%", $0.cpu * 100) } ?? L("medindo…", "measuring…"))
                Metric(label: L("Memória do DebloatCore", "DebloatCore memory"), value: cost.map { formatBytes($0.footprint) } ?? "—")
            }
            Text(L("Atualiza a cada 10 segundos, só com esta tela em uso. O restante da coleta do app fica parado aqui.",
                   "Updates every 10 seconds, only while this screen is in use. The app's other readings are paused here."))
                .font(.caption).foregroundStyle(.secondary)
        }
        .task(id: phase) {
            guard phase == .active else { return }
            memory = MemoryProbe.snapshot()
            var last = SelfUsage.read()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10), tolerance: .seconds(2))
                guard !Task.isCancelled else { return }
                memory = MemoryProbe.snapshot()
                let now = SelfUsage.read()
                if let a = last, let b = now, b.uptime > a.uptime {
                    cost = ((b.cpuSeconds - a.cpuSeconds) / (b.uptime - a.uptime), b.footprint)
                }
                last = now
            }
        }
    }
}

private struct SavingsResultCard: View {
    let comparison: SavingsComparison

    private var headline: (text: String, symbol: String, color: Color) {
        let size = formatBytes(comparison.usedSaving.magnitude)
        switch comparison.verdict {
        case .saves:
            return (L("O Mac usa \(size) a menos com o debloat", "This Mac uses \(size) less with the debloat"), "arrow.down.circle.fill", .green)
        case .noRealDifference:
            return (L("Sem diferença real no total", "No real difference in the total"), "equal.circle.fill", .secondary)
        case .usesMore:
            return (L("O Mac usa \(size) a mais nesta medição", "This Mac uses \(size) more in this measurement"), "arrow.up.circle.fill", .orange)
        }
    }

    var body: some View {
        Card(title: L("Resultado", "Result"), symbol: "chart.bar") {
            Label(headline.text, systemImage: headline.symbol).font(.title3.weight(.semibold)).foregroundStyle(headline.color)
            if comparison.verdict == .noRealDifference {
                Text(L("A diferença foi de \(formatBytes(comparison.usedSaving.magnitude)). A memória varia uns \(formatBytes(comparison.noise)) sozinha, então o total não prova economia.",
                       "The difference was \(formatBytes(comparison.usedSaving.magnitude)). Memory varies by about \(formatBytes(comparison.noise)) on its own, so the total doesn't prove savings."))
                    .font(.callout).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), alignment: .leading)], alignment: .leading) {
                Metric(label: L("Liberado por serviços desligados", "Freed by services turned off"),
                       value: formatBytes(comparison.releasedTotal))
                if let swap = comparison.swapSaving {
                    Metric(label: L("Swap: sem → com", "Swap: without → with"),
                           value: swap == 0 ? L("igual", "same") : "\(formatBytes(comparison.without.swapUsed ?? 0)) → \(formatBytes(comparison.with.swapUsed ?? 0))")
                }
                Metric(label: L("Processos: sem → com", "Processes: without → with"),
                       value: "\(comparison.without.processCount) → \(comparison.with.processCount)")
            }
            ForEach(comparison.caveats.map(text), id: \.self) { caveat in
                Label(caveat, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
            }
            let stuck = comparison.with.disabledStillRunning
            if !stuck.isEmpty {
                Text(L("\(stuck.count) serviços desligados ainda estavam abertos (\(formatBytes(stuck.values.reduce(0, +)))). Reinicie para eles saírem. Com o SIP ligado, o macOS pode abrir alguns de novo.",
                       "\(stuck.count) turned-off services were still running (\(formatBytes(stuck.values.reduce(0, +)))). Restart to clear them. With SIP on, macOS may start some again."))
                    .font(.callout)
            }
            if !comparison.released.isEmpty {
                DisclosureGroup(L("Ver os \(comparison.released.count) serviços que saíram da memória", "See the \(comparison.released.count) services no longer in memory")) {
                    ForEach(comparison.released, id: \.label) { item in
                        HStack { Text(item.label); Spacer(); Text(formatBytes(item.bytes)).monospacedDigit() }.font(.caption)
                    }
                }
            }
        }
    }

    private func text(_ caveat: SavingsComparison.Caveat) -> String {
        switch caveat {
        case .differentApps(let n):
            return L("\(n) app(s) abertos em só uma das medições. Meça de novo com os mesmos apps.", "\(n) app(s) were open in only one measurement. Measure again with the same apps.")
        case .differentUptime:
            return L("O Mac estava ligado há tempos bem diferentes. Meça as duas vezes logo depois de reiniciar.", "The Mac had been on for very different times. Measure both soon after a restart.")
        case .justStarted:
            return L("Uma medição foi feita menos de 5 minutos depois de ligar. O macOS ainda estava abrindo serviços.", "One measurement was taken less than 5 minutes after startup. macOS was still starting services.")
        case .differentMacOS:
            return L("As medições são de versões diferentes do macOS.", "The measurements come from different macOS versions.")
        case .servicesNotMeasured:
            return L("Os serviços não puderam ser medidos em uma das vezes. Só o total vale.", "Services couldn't be measured one of the times. Only the total counts.")
        }
    }
}
