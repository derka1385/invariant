import SwiftUI

struct DetectorSettingsView: View {
    let model: WorkspaceModel
    let space: Workspace

    @Environment(\.dismiss) private var dismiss
    @State private var settings: DetectorSettings?
    @State private var budget = 384
    @State private var problem: String?
    @State private var saved = false
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Réglages IT").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("Contrôle des partages et évaluation du risque sur le Mac hôte.")
                    .foregroundStyle(Brand.muted)
            }

            VStack(spacing: 0) {
                field("Contrôle", value: model.details?.gateTitle ?? "Non vérifié", symbol: "checkmark.shield")
                Divider()
                field("Destination IA", value: model.details?.detectorTitle ?? "Non vérifiée", symbol: "arrow.up.right.square")
                if let version = settings?.model_version {
                    Divider()
                    field("Modèle", value: version, symbol: "cpu")
                }
                if let ready = settings?.ready {
                    Divider()
                    field("Inférence", value: ready ? "Prête" : "Modèle indisponible ou en chargement", symbol: "bolt.horizontal")
                }
            }
            .background(Brand.canvas, in: RoundedRectangle(cornerRadius: 10))

            if settings?.available == true {
                VStack(alignment: .leading, spacing: 8) {
                    Stepper(value: $budget, in: 64...1024, step: 32) {
                        Text("Budget par évaluation · \(budget.formatted()) jetons").font(.callout.weight(.medium))
                    }
                    .disabled(busy)
                    Text("Ce réglage s’applique à l’adaptateur local pour les prochaines évaluations. Si la réponse est incomplète, le contrôle peut demander une revue humaine.")
                        .font(.caption).foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if settings?.persistent != true {
                        Text("Budget appliqué jusqu’au redémarrage de l’adaptateur.")
                            .font(.caption).foregroundStyle(Brand.muted)
                    }
                }
            } else if settings?.available == false {
                Text("Les réglages du modèle sont gérés par l’équipe IT sur l’adaptateur. Cette fenêtre affiche la destination déclarée par l’hôte.")
                    .font(.callout).foregroundStyle(Brand.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if problem == nil {
                ProgressView("Vérification de l’adaptateur…").controlSize(.small)
            }

            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(Brand.status(.review).foreground)
            } else if saved {
                Label("Budget appliqué par l’adaptateur.", systemImage: "checkmark.circle")
                    .font(.callout).foregroundStyle(Brand.status(.allow).foreground)
            }

            HStack {
                Button("Actualiser", systemImage: "arrow.clockwise") { update() }.disabled(busy)
                Spacer()
                Button("Fermer") { dismiss() }.keyboardShortcut(.cancelAction)
                if settings?.available == true {
                    Button("Appliquer", action: { update(budget: budget) })
                        .buttonStyle(.borderedProminent)
                        .disabled(busy || budget == settings?.max_new_tokens)
                }
            }
        }
        .padding(23)
        .frame(width: 472)
        .background(Brand.surface)
        .foregroundStyle(Brand.ink)
        .task { update() }
        .onChange(of: budget) { _, _ in
            if budget != settings?.max_new_tokens { saved = false }
        }
    }

    private func field(_ title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 9) {
            Label(title, systemImage: symbol).font(.callout)
            Spacer(minLength: 10)
            Text(value).font(.callout.weight(.medium)).multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .padding(10)
    }

    private func update(budget requested: Int? = nil) {
        guard !busy else { return }
        busy = true
        saved = false
        problem = nil
        Task {
            defer { busy = false }
            do {
                let fresh = try await model.detectorSettings(for: space.id, budget: requested)
                settings = fresh
                budget = fresh.max_new_tokens ?? budget
                saved = requested != nil && fresh.max_new_tokens == requested
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}
