import MacVeyraCore
import SwiftUI

// Resolve the property wrapper explicitly. The macOS 27 SDK also exports a
// macro named State, whose plugin is unavailable in Command Line Tools.
typealias ViewState<Value> = SwiftUI.State<Value>

struct Card<Content: View>: View {
    let title: String
    var symbol: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).foregroundStyle(.secondary) }
                Text(title).font(.headline)
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.06)))
    }
}

struct Metric: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.monospacedDigit()).fontWeight(.semibold)
        }
        .accessibilityElement(children: .combine)
    }
}

struct LoadingOrEmpty: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) { ProgressView().controlSize(.small); Text(text).foregroundStyle(.secondary) }
    }
}

struct RiskBadge: View {
    let risk: RiskLevel
    var color: Color {
        switch risk {
        case .low: return .green
        case .medium: return .yellow
        case .high: return .orange
        case .critical: return .red
        }
    }
    var body: some View {
        // Texto + cor: a informação não depende só da cor.
        Text(risk.title.localized)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.2)))
            .accessibilityLabel(L("Risco \(risk.title.localized)", "Risk \(risk.title.localized)"))
    }
}


struct MemoryPressureLevelText {
    let raw: String
    var text: String {
        switch raw {
        case "normal": return L("Normal", "Normal")
        case "warning": return L("Elevada", "Elevated")
        case "critical": return L("Crítica", "Critical")
        default: return L("Desconhecida", "Unknown")
        }
    }
    var color: Color {
        switch raw {
        case "normal": return .green
        case "warning": return .yellow
        case "critical": return .red
        default: return .secondary
        }
    }
}

/// Prévia de um plano antes da autorização (Simular → Autorizar).
struct PlanPreview: View {
    let plan: OperationPlan
    let onApply: () -> Void
    @Environment(\.dismiss) private var dismiss
    @ViewState private var confirmHighRisk = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Prévia: \(plan.title)", "Preview: \(plan.title)")).font(.title2.bold())
            Text(L("Nada foi alterado ainda. Revise o que será feito, o que já estava aplicado e o que foi bloqueado.",
                   "Nothing has changed yet. Review what will be done, what was already applied and what was blocked."))
                .foregroundStyle(.secondary)
            HStack(spacing: 20) {
                Metric(label: L("Será alterado", "Will change"), value: "\(plan.executable.count)")
                Metric(label: L("Já aplicado", "Already applied"), value: "\(plan.skipped.count)")
                Metric(label: L("Bloqueado", "Blocked"), value: "\(plan.blocked.count)")
            }
            List {
                if !plan.executable.isEmpty {
                    Section(L("Será alterado", "Will change")) {
                        ForEach(plan.executable) { step in
                            HStack {
                                RiskBadge(risk: step.risk)
                                Text(step.operation.displayCommand).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            }
                        }
                    }
                }
                if !plan.blocked.isEmpty {
                    Section(L("Bloqueado", "Blocked")) {
                        ForEach(plan.blocked) { step in
                            VStack(alignment: .leading) {
                                Text(step.operation.subjectKey).font(.system(.caption, design: .monospaced))
                                Text(step.explanation ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if !plan.skipped.isEmpty {
                    Section(L("Já aplicado", "Already applied")) {
                        ForEach(plan.skipped) { step in
                            Text(step.operation.subjectKey).font(.system(.caption, design: .monospaced))
                        }
                    }
                }
            }
            .frame(minHeight: 280)
            HStack {
                if plan.executable.isEmpty {
                    Text(L("Nenhuma alteração disponível. Confira os estados e motivos na lista.",
                           "No changes are eligible. Check the states and reasons above."))
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Fechar", "Close")) { dismiss() }.keyboardShortcut(.cancelAction)
                } else {
                    Text(L("Toda mudança fica registrada em Histórico e pode ser desfeita.",
                           "Every change is recorded in History and can be undone.")).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Cancelar", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                    Button(L("Aplicar alterações (\(plan.executable.count))", "Apply changes (\(plan.executable.count))")) {
                        if (plan.highestRisk ?? .low) >= .high { confirmHighRisk = true } else { onApply(); dismiss() }
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(minWidth: 680, minHeight: 520)
        .confirmationDialog(L("Este plano inclui itens de risco alto.", "This plan includes high-risk items."),
                            isPresented: $confirmHighRisk) {
            Button(L("Aplicar mesmo assim", "Apply anyway"), role: .destructive) { onApply(); dismiss() }
        } message: {
            Text(L("Recursos ligados a esses serviços deixam de funcionar até você restaurar.",
                   "Features tied to these services stop working until you restore them."))
        }
    }
}
