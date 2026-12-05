import SwiftUI

struct ActivityView: View {
    @Bindable var host: Host
    @State private var filter: ActivityFilter? = .all
    @State private var selectedID: DecisionEvent.ID?
    @State private var search = ""

    @State private var confirmStopAll = false

    private var events: [DecisionEvent] { host.events }

    private var filteredEvents: [DecisionEvent] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let decision = filter?.decision
        return host.events.filter { event in
            (decision == nil || event.decision == decision)
                && (query.isEmpty || [event.path, event.actor, event.decision.title, event.id]
                    .contains { $0.localizedCaseInsensitiveContains(query) })
        }
    }

    private var selected: DecisionEvent? {
        filteredEvents.first { $0.id == selectedID }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 186, ideal: 205, max: 250)
        } content: {
            activity
                .navigationSplitViewColumnWidth(min: 278, ideal: 325, max: 430)
        } detail: {
            if let selected {
                DecisionDetail(event: selected, host: host)
                    .id(selected.id)
            } else {
                ContentUnavailableView(
                    tr("No change selected", "Aucune modification sélectionnée", "Ingen ändring vald"),
                    systemImage: "doc.text.magnifyingglass",
                    description: Text(tr("Select a change to see its decision and policy details.", "Sélectionne une modification pour voir sa décision et sa règle.", "Välj en ändring för att se beslut och policydetaljer."))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Brand.canvas)
            }
        }
        .navigationSplitViewStyle(.balanced)
        .searchable(text: $search, placement: .toolbar, prompt: tr("Search activity", "Rechercher dans l’activité", "Sök i aktivitet"))
        .alert(tr("The host refused", "L’hôte a refusé", "Värden nekade"), isPresented: Binding(get: { host.actionError != nil }, set: { if !$0 { host.actionError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(host.actionError ?? "")
        }
        .confirmationDialog(tr("Stop every write in this project?", "Arrêter toutes les écritures de ce projet ?", "Stoppa alla skrivningar i projektet?"), isPresented: $confirmStopAll) {
            Button(tr("Stop all writes", "Arrêter toutes les écritures", "Stoppa alla skrivningar"), role: .destructive) { Task { await host.suspend("*", true) } }
        } message: {
            Text(tr("No change from anyone, including you, is published until you resume. People can still read.", "Aucune modification, y compris les tiennes, n’est publiée avant la reprise. La lecture reste possible.", "Inga ändringar, inte heller dina, publiceras förrän du återupptar. Läsning fungerar."))
        }
        .onChange(of: filteredEvents.map(\.id), initial: true) { _, visible in
            guard let selectedID, visible.contains(selectedID) else {
                self.selectedID = visible.first
                return
            }
        }
    }

    private var sidebar: some View {
        List(selection: $filter) {
            Section(tr("Decisions", "Décisions", "Beslut")) {
                ForEach(ActivityFilter.allCases) { item in
                    Label(item.title, systemImage: item.symbol)
                        .badge(count(for: item))
                        .tag(item)
                }
            }
            if let overview = host.overview {
                Section(tr("Write access", "Accès en écriture", "Skrivåtkomst")) {
                    ForEach(overview.members) { member in
                        memberRow(member, overview: overview)
                    }
                    if overview.admin {
                        if overview.stopped {
                            Button(tr("Resume all writes", "Reprendre toutes les écritures", "Återuppta alla skrivningar")) { Task { await host.suspend("*", false) } }
                        } else {
                            Button(tr("Emergency stop", "Arrêt d’urgence", "Nödstopp"), role: .destructive) { confirmStopAll = true }
                        }
                    }
                }
                .selectionDisabled()
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                if let logo = Brand.wordmark {
                    Image(nsImage: logo)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 148, height: 49)
                        .frame(height: 27)
                        .clipped()
                        .foregroundStyle(Brand.ink)
                        .accessibilityLabel("INVARIANT")
                } else {
                    Text("INVARIANT")
                        .font(.headline)
                }
                Label(host.overview?.project ?? tr("Not connected", "Non connecté", "Inte ansluten"), systemImage: "folder")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Brand.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 17)
            .padding(.top, 14)
            .padding(.bottom, 18)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Label(serviceStatus.text, systemImage: serviceStatus.symbol)
                .font(.caption)
                .foregroundStyle(Brand.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(17)
        }
    }

    private var activity: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(filter?.decision?.title ?? tr("Sync activity", "Activité de synchronisation", "Synkaktivitet"))
                    .font(.system(size: 29, weight: .semibold))
                    .tracking(-0.9)
                    .foregroundStyle(Brand.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(filteredEvents.count == 1 ? tr("1 change", "1 modification", "1 ändring") : tr("\(filteredEvents.count) changes", "\(filteredEvents.count) modifications", "\(filteredEvents.count) ändringar"))
                    .font(.callout)
                    .foregroundStyle(Brand.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.vertical, 19)

            Divider().overlay(Brand.rule)

            if let problem = host.problem {
                banner(problem, symbol: "exclamationmark.triangle")
            }
            if host.overview?.stopped == true {
                banner(tr("All writes are stopped. Nothing is published.", "Toutes les écritures sont arrêtées. Rien n’est publié.", "Alla skrivningar är stoppade. Inget publiceras."), symbol: "hand.raised")
            }

            if filteredEvents.isEmpty {
                if search.isEmpty {
                    ContentUnavailableView(tr("Nothing here yet", "Rien pour l’instant", "Inget här än"), systemImage: "tray", description: Text(tr("Changes checked by the host appear here.", "Les modifications vérifiées par l’hôte apparaissent ici.", "Ändringar som värden kontrollerat visas här.")))
                        .frame(maxHeight: .infinity)
                } else {
                    ContentUnavailableView.search(text: search)
                }
            } else {
                List(filteredEvents, selection: $selectedID) { event in
                    DecisionRow(event: event)
                        .tag(event.id)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxHeight: .infinity)
        .background(Brand.surface)
    }

    private var serviceStatus: (text: String, symbol: String) {
        guard host.problem == nil, let overview = host.overview else { return (tr("Host offline", "Hôte hors ligne", "Värden offline"), "bolt.horizontal.circle") }
        guard let health = overview.service?.health else { return (tr("Decision service unreachable", "Service de décision injoignable", "Beslutstjänsten nås inte"), "exclamationmark.circle") }
        if health.mock == true { return (tr("Mock decision service, no Prolog or model", "Service de décision simulé, sans Prolog ni modèle", "Simulerad beslutstjänst, utan Prolog eller modell"), "circle.dotted") }
        return health.ready == true ? (tr("Decision service ready", "Service de décision prêt", "Beslutstjänsten redo"), "checkmark.circle") : (tr("Decision service not ready", "Service de décision pas prêt", "Beslutstjänsten inte redo"), "hourglass")
    }

    private func memberRow(_ member: Overview.Member, overview: Overview) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(member.name)
                Text(member.suspended ? tr("Writes stopped", "Écritures arrêtées", "Skrivningar stoppade") : member.owner ? tr("Admin", "Admin", "Admin") : scope(of: member.name, in: overview))
                    .font(.caption)
                    .foregroundStyle(member.suspended ? Brand.status(.block).foreground : Brand.muted)
            }
            Spacer(minLength: 4)
            if overview.admin && !member.owner {
                Button(member.suspended ? tr("Restore", "Rétablir", "Återställ") : tr("Stop", "Arrêter", "Stoppa")) {
                    Task { await host.suspend(member.device, !member.suspended) }
                }
                .controlSize(.small)
                .disabled(host.busy)
                .accessibilityLabel(member.suspended ? tr("Restore writes for \(member.name)", "Rétablir les écritures de \(member.name)", "Återställ skrivningar för \(member.name)") : tr("Stop writes by \(member.name)", "Arrêter les écritures de \(member.name)", "Stoppa skrivningar från \(member.name)"))
            }
        }
    }

    private func scope(of name: String, in overview: Overview) -> String {
        guard let scopes = overview.service?.scopes else { return tr("Scope unknown", "Périmètre inconnu", "Okänd behörighet") }
        let mine = scopes[name.lowercased()] ?? scopes[name] ?? []
        return mine.isEmpty ? tr("No write scope", "Aucun périmètre d’écriture", "Ingen skrivbehörighet") : mine.map { $0 == "*" ? tr("all folders", "tous les dossiers", "alla mappar") : "\($0)/" }.joined(separator: ", ")
    }

    private func banner(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.callout)
            .foregroundStyle(Brand.status(.review).foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Brand.status(.review).background)
            .textSelection(.enabled)
    }

    private func count(for item: ActivityFilter) -> Int {
        guard let decision = item.decision else { return events.count }
        return events.count { $0.decision == decision }
    }
}

private struct DecisionRow: View {
    let event: DecisionEvent

    var body: some View {
        let colors = Brand.status(event.decision)
        HStack(spacing: 11) {
            Image(systemName: event.decision.symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(colors.foreground)
                .frame(width: 23, height: 23)
                .background(colors.background, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(event.fileName)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Text(event.path)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 3)
            VStack(alignment: .trailing, spacing: 5) {
                Text(event.decision.title)
                    .font(.caption.weight(.medium))
                Text("\(event.actor) · \(event.date.formatted(.dateTime.hour().minute()))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}
