import SwiftUI

struct DetectorSettingsView: View {
    let model: WorkspaceModel
    let space: Workspace
    var embedded = false

    @Environment(\.dismiss) private var dismiss
    @State private var settings: DetectorSettings?
    @State private var budget = 384
    @State private var problem: String?
    @State private var saved = false
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            VStack(alignment: .leading, spacing: 7) {
                Text(tr("IT settings", "Réglages IT", "IT-inställningar")).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text(tr("Sharing control and risk assessment on the host Mac.", "Contrôle des partages et évaluation du risque sur le Mac hôte.", "Delningskontroll och riskbedömning på värd-Macen."))
                    .foregroundStyle(Brand.muted)
            }

            VStack(spacing: 0) {
                field(tr("Gate", "Contrôle", "Grind"), value: model.details?.gateTitle ?? tr("Not verified", "Non vérifié", "Ej verifierat"), symbol: "checkmark.shield")
                Divider()
                field(tr("AI destination", "Destination IA", "AI-destination"), value: model.details?.detectorTitle ?? tr("Not verified", "Non vérifiée", "Ej verifierad"), symbol: "arrow.up.right.square")
                if let version = settings?.model_version {
                    Divider()
                    field(tr("Model", "Modèle", "Modell"), value: version, symbol: "cpu")
                }
                if let ready = settings?.ready {
                    Divider()
                    field(tr("Inference", "Inférence", "Inferens"), value: ready ? tr("Ready", "Prête", "Redo") : tr("Model unavailable or loading", "Modèle indisponible ou en chargement", "Modellen är otillgänglig eller laddas"), symbol: "bolt.horizontal")
                }
            }
            .background(Brand.canvas, in: RoundedRectangle(cornerRadius: 10))

            if settings?.available == true {
                VStack(alignment: .leading, spacing: 8) {
                    Stepper(value: $budget, in: 64...1024, step: 32) {
                        Text(tr("Budget per assessment · \(budget.formatted()) tokens", "Budget par évaluation · \(budget.formatted()) jetons", "Budget per bedömning · \(budget.formatted()) tokens")).font(.callout.weight(.medium))
                    }
                    .disabled(busy)
                    Text(tr("This applies to the local adapter for the next assessments. If an answer is incomplete, the gate may ask for human review.", "Ce réglage s’applique à l’adaptateur local pour les prochaines évaluations. Si la réponse est incomplète, le contrôle peut demander une revue humaine.", "Gäller den lokala adaptern för kommande bedömningar. Om svaret är ofullständigt kan grinden begära mänsklig granskning."))
                        .font(.caption).foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if settings?.persistent != true {
                        Text(tr("Budget applied until the adapter restarts.", "Budget appliqué jusqu’au redémarrage de l’adaptateur.", "Budgeten gäller tills adaptern startas om."))
                            .font(.caption).foregroundStyle(Brand.muted)
                    }
                }
            } else if settings?.available == false {
                Text(tr("Model settings are managed by IT on the adapter. This shows the destination the host declares.", "Les réglages du modèle sont gérés par l’équipe IT sur l’adaptateur. Cette fenêtre affiche la destination déclarée par l’hôte.", "Modellinställningar hanteras av IT på adaptern. Här visas destinationen värden anger."))
                    .font(.callout).foregroundStyle(Brand.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if problem == nil {
                ProgressView(tr("Checking the adapter…", "Vérification de l’adaptateur…", "Kontrollerar adaptern…")).controlSize(.small)
            }

            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(Brand.status(.review).foreground)
            } else if saved {
                Label(tr("Budget applied by the adapter.", "Budget appliqué par l’adaptateur.", "Budgeten tillämpad av adaptern."), systemImage: "checkmark.circle")
                    .font(.callout).foregroundStyle(Brand.status(.allow).foreground)
            }

            HStack {
                Button(tr("Refresh", "Actualiser", "Uppdatera"), systemImage: "arrow.clockwise") { update() }.disabled(busy)
                Spacer()
                if !embedded {
                    Button(tr("Close", "Fermer", "Stäng")) { dismiss() }.keyboardShortcut(.cancelAction)
                }
                if settings?.available == true {
                    Button(tr("Apply", "Appliquer", "Tillämpa"), action: { update(budget: budget) })
                        .buttonStyle(.borderedProminent)
                        .disabled(busy || budget == settings?.max_new_tokens)
                }
            }
        }
        .padding(23)
        .frame(width: embedded ? nil : 472)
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
                problem = describe(error)
            }
        }
    }
}
