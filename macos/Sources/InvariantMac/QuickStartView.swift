import SwiftUI

struct QuickStartView: View {
    private enum Step: Int, CaseIterable {
        case welcome, model, review, journal

        var title: String {
            switch self {
            case .welcome: tr("Welcome to INVARIANT", "Bienvenue dans INVARIANT", "Välkommen till INVARIANT")
            case .model: AboutDetector.title
            case .review: tr("Review a protected edit", "Examiner une modification protégée", "Granska en skyddad ändring")
            case .journal: tr("Find the decision in the audit log", "Retrouver la décision dans le journal d’audit", "Hitta beslutet i granskningsloggen")
            }
        }

        var subtitle: String {
            switch self {
            case .welcome:
                tr("A workspace is a shared folder with its own publication rules. INVARIANT checks proposed file changes before they can reach teammates.",
                   "Un espace de travail est un dossier partagé avec ses propres règles de publication. INVARIANT vérifie les modifications proposées avant qu’elles ne parviennent à l’équipe.",
                   "En arbetsyta är en delad mapp med egna publiceringsregler. INVARIANT kontrollerar föreslagna filändringar innan de kan nå teamet.")
            case .model:
                tr("The publication gate checks the rules and can ask the model for a risk assessment.",
                   "Le contrôle de publication applique les règles et peut demander au modèle une évaluation du risque.",
                   "Publiceringsgrinden kontrollerar reglerna och kan be modellen om en riskbedömning.")
            case .review:
                tr("Imagine a teammate changes the retention period in a protected settings file. Submit the sample edit and take the owner’s role.",
                   "Imagine qu’un collègue modifie la durée de conservation dans un fichier de réglages protégé. Soumets la modification d’exemple et prends le rôle du responsable.",
                   "Tänk dig att en kollega ändrar lagringstiden i en skyddad inställningsfil. Skicka in exempeländringen och agera som arbetsytans ägare.")
            case .journal:
                tr("In a live workspace, the audit log shows who proposed a change, which rule applied and what happened. Search by file path to follow one change.",
                   "Dans un espace connecté, le journal d’audit indique qui a proposé une modification, quelle règle s’est appliquée et ce qui s’est passé. Recherche le chemin d’un fichier pour suivre une modification.",
                   "I en ansluten arbetsyta visar granskningsloggen vem som föreslog en ändring, vilken regel som gällde och vad som hände. Sök på filens sökväg för att följa en ändring.")
            }
        }
    }

    private enum SampleChange {
        case draft, held, approved, rejected

        var answer: (label: String, detail: String, state: Custody)? {
            switch self {
            case .draft, .held: nil
            case .approved:
                (tr("Approved", "Approuvée", "Godkänd"),
                 tr("The reviewed edit could now reach the team.", "La modification examinée pourrait maintenant parvenir à l’équipe.", "Den granskade ändringen kan nu nå teamet."), .live)
            case .rejected:
                (tr("Rejected", "Rejetée", "Avvisad"),
                 tr("The edit would stay on the sender’s Mac.", "La modification resterait sur le Mac de l’expéditeur.", "Ändringen stannar på avsändarens Mac."), .sealed)
            }
        }
    }

    let openSampleWorkspace: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.welcome
    @State private var sample = SampleChange.draft

    static var menuTitle: String { tr("Quick Start", "Prise en main", "Kom igång") }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    PageHeader(title: step.title, subtitle: step.subtitle) {
                        Tag(text: tr("Sample data", "Données d’exemple", "Exempeldata"), state: .info)
                    }
                    switch step {
                    case .welcome: welcome
                    case .model: AboutDetector()
                    case .review: review
                    case .journal: journal
                    }
                }
                .padding(Space.xl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(step)
            Rule()
            controls.padding(.horizontal, Space.xl).padding(.vertical, Space.m)
        }
        .frame(width: 600, height: 435)
        .foregroundStyle(Brand.ink)
        .background(Brand.canvas)
        .tint(Brand.cobalt)
    }

    private var welcome: some View {
        Register(title: tr("Where to start", "Par où commencer", "Var du börjar")) {
            VStack(alignment: .leading, spacing: Space.m) {
                Text(Destination.workspaces.guide)
                Text(tr("This tour uses a fictional edit. You can practise approving or rejecting it without changing your files or workspace policy.",
                        "Ce parcours utilise une modification fictive. Entraîne-toi à l’approuver ou à la rejeter sans changer tes fichiers ni la politique de ton espace.",
                        "Den här guiden använder en fiktiv ändring. Du kan öva på att godkänna eller avvisa den utan att ändra dina filer eller arbetsytans policy."))
            }
            .font(Typo.body).foregroundStyle(Brand.muted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.m)
        }
    }

    private var review: some View {
        Register(title: "config/storage.yml") {
            VStack(alignment: .leading, spacing: Space.m) {
                switch sample {
                case .draft:
                    Button(tr("Submit sample edit", "Soumettre la modification", "Skicka in exempeländringen")) { sample = .held }
                        .buttonStyle(.borderedProminent)
                case .held, .approved, .rejected:
                    if let answer = sample.answer {
                        StateLabel(state: answer.state, text: answer.label)
                    } else {
                        StateLabel(state: .held, text: tr("Held for review", "En attente d’examen", "Väntar på granskning"))
                        Text(tr("The workspace rule requires an owner to review edits to this file.",
                                "La règle de l’espace exige qu’un responsable examine les modifications de ce fichier.",
                                "Arbetsytans regel kräver att en ägare granskar ändringar i den här filen."))
                            .font(Typo.body).foregroundStyle(Brand.muted)
                    }
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text("− retention_days: 30").foregroundStyle(Custody.sealed.tint)
                        Text("+ retention_days: 7").foregroundStyle(Custody.live.tint)
                    }
                    .font(Typo.mono)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tr("Retention changed from 30 days to 7 days", "La conservation passe de 30 à 7 jours", "Lagringstiden ändrades från 30 till 7 dagar"))
                    if let answer = sample.answer {
                        Text(answer.detail).font(Typo.body).foregroundStyle(Brand.muted)
                        Button(tr("Try again", "Réessayer", "Försök igen")) { sample = .draft }
                    } else {
                        HStack(spacing: Space.s) {
                            Button(tr("Reject sample", "Rejeter l’exemple", "Avvisa exemplet")) { sample = .rejected }
                            Button(tr("Approve sample", "Approuver l’exemple", "Godkänn exemplet")) { sample = .approved }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.m)
        }
    }

    @ViewBuilder private var journal: some View {
        if let answer = sample.answer {
            Register(title: tr("Sample audit entry", "Exemple d’entrée du journal", "Exempelpost i granskningsloggen")) {
                FactRow(label: tr("File", "Fichier", "Fil"), value: "config/storage.yml", mono: true)
                Rule()
                FactRow(label: tr("Proposed by", "Proposée par", "Föreslagen av"), value: "Bob")
                Rule()
                FactRow(label: tr("Rule", "Règle", "Regel"), value: "protected.review", mono: true)
                Rule()
                FactRow(label: tr("Owner’s decision", "Décision du responsable", "Ägarens beslut"), value: answer.label)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: Space.s) {
            Text(tr("Step \(step.rawValue + 1) of \(Step.allCases.count)",
                    "Étape \(step.rawValue + 1) sur \(Step.allCases.count)",
                    "Steg \(step.rawValue + 1) av \(Step.allCases.count)"))
                .font(Typo.small).foregroundStyle(Brand.muted)
            if let previous = Step(rawValue: step.rawValue - 1) {
                Button(tr("Back", "Retour", "Tillbaka")) { step = previous }
            }
            Spacer()
            if let next = Step(rawValue: step.rawValue + 1) {
                Button(tr("Skip tour", "Passer le parcours", "Hoppa över guiden")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(step == .review ? tr("View audit entry", "Voir l’entrée du journal", "Visa loggposten")
                                       : tr("Continue", "Continuer", "Fortsätt")) { step = next }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(step == .review && sample.answer == nil)
            } else {
                Button(tr("Open sample workspace", "Ouvrir l’espace d’exemple", "Öppna exempelarbetsytan")) {
                    openSampleWorkspace()
                    dismiss()
                }
                Button(tr("Done", "Terminer", "Klar")) { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .controlSize(.large)
    }
}
