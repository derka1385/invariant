import SwiftUI

struct WorkspaceReviewView: View {
    @State private var host: Host
    @State private var selectedID: DecisionEvent.ID?
    @State private var confirmStop = false

    init(model: WorkspaceModel, space: Workspace) {
        let id = space.id
        _host = State(initialValue: Host(
            reader: { try await model.securityOverview(for: id) },
            writer: { action, body in try await model.securityAction(action, fields: body, for: id) }
        ))
    }

    private var selected: DecisionEvent? { host.events.first { $0.id == selectedID } }
    private var canManage: Bool { host.overview?.admin == true && host.problem == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(tr("Changes to synchronise", "Modifications à synchroniser", "Ändringar att synkronisera"))
                        .font(.title2.weight(.medium)).accessibilityAddTraits(.isHeader)
                    Text(instructions)
                        .font(.callout).foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 10)
                if canManage {
                    if host.overview?.stopped == true {
                        Button(tr("Resume writes", "Reprendre les écritures", "Återuppta skrivningar")) { Task { await host.suspend("*", false) } }
                            .buttonStyle(.bordered).disabled(host.busy)
                    } else {
                        Button(tr("Pause writes", "Suspendre les écritures", "Pausa skrivningar"), systemImage: "pause") { confirmStop = true }
                            .buttonStyle(.bordered).disabled(host.busy)
                    }
                }
            }

            if let problem = host.problem {
                Text(problem)
                    .font(.callout).foregroundStyle(Brand.status(.review).foreground)
            }

            if host.events.isEmpty {
                if host.overview != nil {
                    ContentUnavailableView(
                        tr("No change recorded", "Aucune modification enregistrée", "Inga ändringar registrerade"),
                        systemImage: "tray",
                        description: Text(tr("Changes checked by the host will appear here.", "Les modifications vérifiées par l’hôte apparaîtront ici.", "Ändringar som värden kontrollerat visas här."))
                    )
                    .frame(maxWidth: .infinity, minHeight: 180)
                } else if host.problem == nil {
                    ProgressView(tr("Loading changes…", "Chargement des modifications…", "Läser in ändringar…"))
                        .frame(maxWidth: .infinity, minHeight: 150)
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            ForEach(host.events) { entry in row(entry) }
                        }
                        .padding(8)
                    }
                    .frame(width: 244, height: 410)
                    Divider().frame(height: 410)
                    if let selected {
                        DecisionDetail(event: selected, host: host, compact: true)
                            .id(selected.id)
                            .frame(maxWidth: .infinity)
                            .frame(height: 410)
                    } else {
                        ContentUnavailableView(tr("Choose a change", "Choisis une modification", "Välj en ändring"), systemImage: "doc.text")
                            .frame(maxWidth: .infinity)
                            .frame(height: 410)
                    }
                }
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Brand.rule) }
            }
        }
        .task { await host.watch() }
        .onChange(of: host.events.map(\.id), initial: true) { _, ids in
            if selectedID.map(ids.contains) != true { selectedID = ids.first }
        }
        .alert(tr("Action refused by the host", "Action refusée par l’hôte", "Åtgärden nekades av värden"), isPresented: Binding(
            get: { host.actionError != nil },
            set: { if !$0 { host.actionError = nil } }
        )) {
            Button(tr("Close", "Fermer", "Stäng"), role: .cancel) {}
        } message: {
            Text(host.actionError ?? "")
        }
        .confirmationDialog(tr("Pause every write in this workspace?", "Suspendre toutes les écritures de cet espace ?", "Pausa alla skrivningar i arbetsytan?"), isPresented: $confirmStop) {
            Button(tr("Pause writes", "Suspendre les écritures", "Pausa skrivningar"), role: .destructive) { Task { await host.suspend("*", true) } }
        } message: {
            Text(tr("Members keep the last published version. Checking new changes resumes after reactivation.", "Les membres gardent la dernière version publiée. Le contrôle des nouveaux changements reprendra après la réactivation.", "Medlemmar behåller senaste publicerade version. Kontroll av nya ändringar återupptas efter aktivering."))
        }
    }

    private var instructions: String {
        guard let overview = host.overview else { return tr("See the results of the host’s checks.", "Consulte le résultat des vérifications effectuées par l’hôte.", "Se resultatet av värdens kontroller.") }
        if overview.stopped { return tr("Writes are paused. Files already received stay available.", "Les écritures sont suspendues. Les fichiers déjà reçus restent accessibles.", "Skrivningar är pausade. Mottagna filer finns kvar.") }
        if overview.service?.health?.mode == "human_review" {
            return overview.admin ? tr("Check each change before publishing it to members’ folders.", "Vérifie chaque modification avant de la publier dans les dossiers des membres.", "Kontrollera varje ändring innan den publiceras till medlemmarna.")
                                  : tr("Your changes must be approved by the owner before they are shared.", "Tes modifications doivent être validées par le responsable avant leur partage.", "Dina ändringar måste godkännas av ägaren innan de delas.")
        }
        return overview.admin ? tr("Check held changes and decide whether to publish them.", "Vérifie les modifications retenues et décide de leur publication.", "Granska kvarhållna ändringar och besluta om publicering.")
                              : tr("See the state of the changes you sent to the host.", "Consulte l’état de tes modifications envoyées à l’hôte.", "Se läget för ändringar du skickat till värden.")
    }

    private func row(_ event: DecisionEvent) -> some View {
        let active = event.id == selectedID
        let status = Brand.status(event.decision)
        return Button {
            selectedID = event.id
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Image(systemName: event.decision.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(status.foreground)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.fileName).font(.callout.weight(.medium)).lineLimit(1)
                    Text(event.decision.title).font(.caption).foregroundStyle(Brand.muted)
                }
                Spacer(minLength: 3)
                Text(event.date, format: .dateTime.hour().minute())
                    .font(.caption.monospacedDigit()).foregroundStyle(Brand.muted)
            }
            .padding(10)
            .background(active ? Brand.accent.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
