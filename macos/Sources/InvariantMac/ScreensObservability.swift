import AppKit
import SwiftUI

// MARK: - Network Topology

struct TopologyScreen: View {
    @Bindable var shell: ShellModel

    var body: some View {
        if let space = shell.space, let details = shell.details {
            Screen {
                PageHeader(
                    title: tr("Network Topology", "Topologie réseau", "Nätverkstopologi"),
                    subtitle: tr("Devices, the gate, the database and shared storage of \(space.name). Live requests travel the routes as they happen.",
                                 "Appareils, contrôle, base de données et stockage partagé de \(space.name). Les requêtes parcourent les routes en direct.",
                                 "Enheter, grinden, databasen och delad lagring i \(space.name). Förfrågningar färdas längs rutterna i realtid."),
                    scope: .workspace(space.name)
                )
                if details.manager {
                    ManagerView(details: details, isDemo: shell.workspace.demo, snapshotDate: shell.workspace.lastLiveSnapshot)
                } else {
                    WorkspaceOverview(details: details, isDemo: shell.workspace.demo, snapshotDate: shell.workspace.lastLiveSnapshot,
                                      showTransfers: { shell.destination = .activity }, showActivity: { shell.destination = .audit })
                }
            }
        } else {
            NeedsWorkspace(shell: shell, destination: .topology,
                           purpose: tr("Live map of devices and the gate.", "Carte en direct des appareils et du contrôle.",
                                       "Livekarta över enheter och grinden."))
        }
    }
}

// MARK: - Activity

struct ActivityScreen: View {
    @Bindable var shell: ShellModel

    var body: some View {
        if let space = shell.space {
            Screen {
                PageHeader(
                    title: tr("Activity", "Activité", "Aktivitet"),
                    subtitle: tr("What this Mac is sending and receiving for \(space.name), the transfer mode, and anything waiting locally.",
                                 "Ce que ce Mac envoie et reçoit pour \(space.name), le mode de transfert et ce qui attend en local.",
                                 "Vad den här Macen skickar och tar emot för \(space.name), överföringsläget och vad som väntar lokalt."),
                    scope: .device
                )
                if shell.workspace.demo {
                    ModuleStatus(kind: .needsWorkspace,
                                 title: tr("Transfers need a live workspace", "Les transferts nécessitent un espace connecté", "Överföringar kräver en ansluten arbetsyta"),
                                 detail: tr("The demonstration has no local folder to synchronise.", "La démonstration n’a pas de dossier local à synchroniser.",
                                            "Demonstrationen har ingen lokal mapp att synkronisera."))
                } else {
                    WorkspaceTransitView(model: shell.workspace, space: space, showReview: { shell.destination = .approvals })
                        .id(space.id)
                }
            }
        } else {
            NeedsWorkspace(shell: shell, destination: .activity,
                           purpose: tr("Transfers of this Mac.", "Transferts de ce Mac.", "Den här Macens överföringar."))
        }
    }
}

// MARK: - Audit Logs

struct AuditScreen: View {
    @Bindable var shell: ShellModel
    @State private var filter = ActivityFilter.all
    @State private var selected: DecisionEvent.ID?
    @State private var copied = false

    private var events: [DecisionEvent] {
        (shell.host?.events ?? [])
            .filter { filter.decision == nil || $0.decision == filter.decision }
            .filter { matches(shell.search, $0.path, $0.actor, $0.policyRule, $0.reason, $0.id) }
    }

    var body: some View {
        if let space = shell.space, !shell.workspace.demo {
            Screen {
                PageHeader(
                    title: tr("Audit Logs", "Journal d’audit", "Granskningslogg"),
                    subtitle: tr("Each change the host is tracking for \(space.name), with its latest decision, rule and answer. The full hash-chained journal stays on the host.",
                                 "Chaque modification suivie par l’hôte pour \(space.name), avec sa dernière décision, sa règle et la réponse. Le journal complet, chaîné par empreinte, reste sur l’hôte.",
                                 "Varje ändring värden följer för \(space.name), med senaste beslut, regel och svar. Den fullständiga hashkedjade journalen finns kvar på värden."),
                    scope: .workspace(space.name)
                ) {
                    Picker(tr("Decision", "Décision", "Beslut"), selection: $filter) {
                        ForEach(ActivityFilter.allCases) { item in Text(filterTitle(item)).tag(item) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 300)
                    Button(copied ? tr("Copied", "Copié", "Kopierat") : tr("Copy CSV", "Copier CSV", "Kopiera CSV"), systemImage: "doc.on.doc") { copyCSV() }
                        .disabled(events.isEmpty)
                }
                if let problem = shell.host?.problem { Notice(text: problem) }

                Register(title: tr("Decisions", "Décisions", "Beslut"), count: events.count) {
                    Text(tr("Verify the chain on the host with: npm run invariant:verify-audit",
                            "Vérifie la chaîne sur l’hôte avec : npm run invariant:verify-audit",
                            "Verifiera kedjan på värden med: npm run invariant:verify-audit"))
                        .font(Typo.caption).foregroundStyle(Brand.faint).textSelection(.enabled)
                } content: {
                    header
                    Rule()
                    if shell.host?.overview == nil && shell.host?.problem == nil {
                        RegisterLoading(lines: 6)
                    } else if events.isEmpty {
                        RegisterEmpty(title: tr("No line matches", "Aucune ligne ne correspond", "Inga rader matchar"),
                                      detail: tr("Decisions appear as soon as a member publishes. Change the filter or the search to widen the view.",
                                                 "Les décisions apparaissent dès qu’un membre publie. Change le filtre ou la recherche.",
                                                 "Beslut visas så fort en medlem publicerar. Ändra filtret eller sökningen."))
                    }
                    LazyVStack(spacing: 0) {
                        ForEach(events) { event in
                            Button {
                                selected = selected == event.id ? nil : event.id
                            } label: {
                                line(event)
                            }
                            .buttonStyle(HoverRow())
                            if selected == event.id { detail(event) }
                            Rule()
                        }
                    }
                }
            }
        } else if shell.workspace.demo {
            DemoUnavailable(shell: shell, destination: .audit)
        } else {
            NeedsWorkspace(shell: shell, destination: .audit,
                           purpose: tr("The host’s decision journal.", "Le journal des décisions de l’hôte.", "Värdens beslutsjournal."))
        }
    }

    private func filterTitle(_ item: ActivityFilter) -> String {
        switch item {
        case .all: tr("All", "Tout", "Alla")
        case .review: tr("Held", "Retenues", "Kvarhållna")
        case .allow: tr("Published", "Publiées", "Publicerade")
        case .block: tr("Refused", "Refusées", "Nekade")
        }
    }

    private var header: some View {
        HStack(spacing: Space.m) {
            Text(tr("TIME", "HEURE", "TID")).frame(width: 70, alignment: .leading)
            Text(tr("MEMBER", "MEMBRE", "MEDLEM")).frame(width: 110, alignment: .leading)
            Text(tr("PATH", "CHEMIN", "SÖKVÄG")).frame(maxWidth: .infinity, alignment: .leading)
            Text(tr("RULE", "RÈGLE", "REGEL")).frame(width: 150, alignment: .leading)
            Text(tr("OUTCOME", "RÉSULTAT", "UTFALL")).frame(width: 190, alignment: .leading)
        }
        .font(Typo.label).tracking(0.6).foregroundStyle(Brand.faint)
        .padding(.horizontal, Space.m).frame(height: 28)
    }

    private func line(_ event: DecisionEvent) -> some View {
        HStack(spacing: Space.m) {
            Text(event.date.clock).font(Typo.caption.monospacedDigit()).foregroundStyle(Brand.muted).frame(width: 70, alignment: .leading)
            Text(event.actor).font(Typo.small).lineLimit(1).frame(width: 110, alignment: .leading)
            Text(event.path).font(Typo.mono).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
            Text(event.policyRule).font(.system(size: 11, design: .monospaced)).foregroundStyle(Brand.muted).lineLimit(1)
                .frame(width: 150, alignment: .leading)
            StateLabel(state: Custody(event.decision), text: event.status).lineLimit(1).frame(width: 190, alignment: .leading)
        }
        .padding(.horizontal, Space.m).frame(minHeight: 34)
        .background(selected == event.id ? Brand.cobalt.opacity(0.08) : .clear)
        .contentShape(Rectangle())
    }

    private func detail(_ event: DecisionEvent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule()
            FactRow(label: tr("Event", "Événement", "Händelse"), value: event.id, mono: true)
            FactRow(label: tr("Reason", "Motif", "Orsak"), value: event.reason)
            FactRow(label: tr("Policy verdict", "Verdict de la politique", "Policybedömning"), value: event.policyVerdict)
            FactRow(label: tr("Risk detector", "Détecteur de risque", "Riskdetektor"), value: "\(event.detectorVerdict) · \(event.detectorModel)")
            FactRow(label: tr("Latency", "Latence", "Latens"), value: event.latency.map { "\($0) ms" } ?? "—")
        }
        .padding(.leading, 70)
        .background(Brand.canvas.opacity(0.5))
    }

    private func copyCSV() {
        func cell(_ value: String) -> String { "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        let rows = events.map { event in
            [ISO8601DateFormatter().string(from: event.date), event.actor, event.path, event.decision.rawValue, event.status,
             event.policyRule, event.policyVerdict, event.detectorVerdict, event.latency.map(String.init) ?? "", event.id].map(cell)
                .joined(separator: ",")
        }
        let csv = (["time,member,path,decision,status,rule,policy_verdict,detector_verdict,latency_ms,event_id"] + rows).joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(csv, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}

// MARK: - Analytics

struct AnalyticsScreen: View {
    @Bindable var shell: ShellModel

    var body: some View {
        if let space = shell.space, let details = shell.details {
            let events = details.events
            Screen {
                PageHeader(
                    title: tr("Analytics", "Analyses", "Analys"),
                    subtitle: tr("Counted from the decisions and requests the host currently retains for \(space.name). Nothing is extrapolated.",
                                 "Calculé sur les décisions et demandes que l’hôte conserve pour \(space.name). Rien n’est extrapolé.",
                                 "Räknat på de beslut och förfrågningar värden behåller för \(space.name). Inget extrapoleras."),
                    scope: .workspace(space.name)
                ) {
                    Tag(text: "n = \(events.count)", state: shell.workspace.demo ? .info : .idle)
                }
                if shell.workspace.demo {
                    Notice(text: tr("Sample data from the demonstration.", "Données d’exemple de la démonstration.", "Exempeldata från demonstrationen."), state: .info)
                }
                if events.isEmpty {
                    ModuleStatus(kind: .notConfigured,
                                 title: tr("Nothing to count yet", "Rien à compter pour l’instant", "Inget att räkna än"),
                                 detail: tr("Analytics fill from real decisions. Long-term retention and trends need an analytics store, which is not part of this build.",
                                            "Les analyses se remplissent avec les décisions réelles. La conservation longue et les tendances demandent un stockage dédié, absent de cette version.",
                                            "Analysen fylls av verkliga beslut. Långtidslagring och trender kräver en analysdatabas som inte ingår i versionen."))
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 20) { columns(events, details) }
                        VStack(alignment: .leading, spacing: 20) { columns(events, details) }
                    }
                    Text(tr("Long-term trends need an analytics store (not configured). These figures cover only what the host keeps in memory.",
                            "Les tendances longues demandent un stockage d’analyse (non configuré). Ces chiffres couvrent ce que l’hôte garde en mémoire.",
                            "Långsiktiga trender kräver en analysdatabas (ej konfigurerad). Siffrorna gäller det värden håller i minnet."))
                        .font(Typo.small).foregroundStyle(Brand.muted)
                }
            }
        } else {
            NeedsWorkspace(shell: shell, destination: .analytics,
                           purpose: tr("Counts over retained decisions.", "Comptes sur les décisions conservées.", "Räkningar över sparade beslut."))
        }
    }

    @ViewBuilder
    private func columns(_ events: [SyncEvent], _ details: WorkspaceDetails) -> some View {
        let byDecision: [(String, Int, Custody)] = [
            (tr("Published", "Publiées", "Publicerade"), events.count { $0.committed }, .live),
            (tr("Held for review", "Retenues", "Kvarhållna"), events.count { $0.kind == .review }, .held),
            (tr("Refused", "Refusées", "Nekade"), events.count { $0.kind == .block }, .sealed),
            (tr("Allowed, not confirmed", "Autorisées non confirmées", "Tillåtna, ej bekräftade"), events.count { $0.kind == .allow && !$0.committed }, .idle)
        ]
        Bars(title: tr("Decisions by outcome", "Décisions par résultat", "Beslut per utfall"), rows: byDecision, total: events.count)
        let members = Dictionary(grouping: events, by: \.actor).map { ($0.key, $0.value.count, Custody.info) }.sorted { $0.1 > $1.1 }
        Bars(title: tr("Decisions by member", "Décisions par membre", "Beslut per medlem"), rows: Array(members.prefix(8)), total: events.count)
        let rules = Dictionary(grouping: events.compactMap(\.policyRule), by: { $0 }).map { ($0.key, $0.value.count, Custody.info) }.sorted { $0.1 > $1.1 }
        let latencies = events.compactMap(\.latency).sorted()
        VStack(alignment: .leading, spacing: 20) {
            Bars(title: tr("Rules applied", "Règles appliquées", "Tillämpade regler"), rows: Array(rules.prefix(6)), total: events.count)
            Register(title: tr("Gate latency", "Latence du contrôle", "Grindens latens"), count: latencies.count) {
                if latencies.isEmpty {
                    RegisterEmpty(title: tr("No latency reported", "Aucune latence signalée", "Ingen latens rapporterad"),
                                  detail: tr("The decision service did not report timings.", "Le service de décision n’a pas transmis de durée.",
                                             "Beslutstjänsten rapporterade inga tider."))
                } else {
                    FactRow(label: tr("Median", "Médiane", "Median"), value: "\(latencies[latencies.count / 2]) ms")
                    Rule()
                    FactRow(label: tr("Maximum", "Maximum", "Max"), value: "\(latencies.last ?? 0) ms")
                }
            }
        }
    }
}

private struct Bars: View {
    let title: String
    let rows: [(String, Int, Custody)]
    let total: Int

    var body: some View {
        Register(title: title) {
            if rows.isEmpty {
                RegisterEmpty(title: tr("No data", "Aucune donnée", "Inga data"), detail: "—")
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        StateLabel(state: row.2, text: row.0).lineLimit(1)
                        Spacer()
                        Text(row.1, format: .number).font(Typo.small.monospacedDigit().weight(.medium))
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Brand.raised)
                            Rectangle().fill(row.2 == .info ? Brand.cobalt : row.2.tint)
                                .frame(width: total == 0 ? 0 : proxy.size.width * CGFloat(row.1) / CGFloat(total))
                        }
                    }
                    .frame(height: 4)
                    .accessibilityHidden(true)
                }
                .padding(.horizontal, Space.m).padding(.vertical, 9)
            }
        }
        .frame(minWidth: 240)
    }
}
