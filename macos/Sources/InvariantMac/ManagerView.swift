import SwiftUI

struct ManagerView: View {
    let details: WorkspaceDetails
    var isDemo = false
    var snapshotDate: Date?

    @State private var presence = MemberPresenceFilter.all
    @State private var feed = ManagerFeed.requests
    @State private var memberID: String?
    @State private var traceID: String?
    @State private var page: Int?
    @State private var expanded = false

    private let membersPerPage = 6

    private var members: [WorkspaceMember] {
        details.members.filter { presence.matches($0.presence) }
    }

    private var traces: [ManagerTrace] {
        let visibleIDs = Set(members.map(\.id))
        let values = switch feed {
        case .requests: (details.tracking?.requests ?? []).map(ManagerTrace.request)
        case .decisions: details.events.map(ManagerTrace.decision)
        }
        return values.filter { item in
            if let memberID { return item.memberID == memberID }
            return presence == .all || visibleIDs.contains(item.memberID)
        }
    }

    private var selectedTrace: ManagerTrace? {
        if let traceID { return traces.first { $0.id == traceID } }
        return traces.first
    }

    private var pageCount: Int { max(1, (members.count + membersPerPage - 1) / membersPerPage) }

    private var currentPage: Int {
        if let page { return min(page, pageCount - 1) }
        let sourceID = memberID ?? selectedTrace?.memberID
        guard let sourceID, let index = members.firstIndex(where: { $0.id == sourceID }) else { return 0 }
        return index / membersPerPage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            mapPanel
            journal
        }
        .onAppear {
            if details.tracking == nil { feed = .decisions }
        }
        .onChange(of: details.members.map(\.id)) { _, ids in
            if let memberID, !ids.contains(memberID) { resetSelection() }
        }
        .onChange(of: details.tracking != nil) { previous, available in
            if available && !previous && details.events.isEmpty { feed = .requests }
        }
        .onChange(of: feed) { _, _ in
            traceID = nil
            page = nil
            expanded = false
        }
        .onChange(of: selectedTrace?.id) { _, trace in
            if trace == nil && traceID != nil { traceID = nil }
        }
    }

    private var mapPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(tr("Activity map", "Carte d’activité", "Aktivitetskarta"))
                            .font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        Text(tr("Follow the team’s requests from origin to destination.", "Suis les demandes de l’équipe, de leur origine à leur destination.", "Följ teamets förfrågningar från källa till mål."))
                            .font(.callout).foregroundStyle(Brand.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Label(snapshotTitle, systemImage: snapshotIcon)
                        .font(.caption.weight(.medium)).foregroundStyle(Brand.muted)
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .background(Brand.canvas, in: RoundedRectangle(cornerRadius: 6))
                        .help(snapshotDescription)
                }
                HStack(spacing: 7) {
                    ForEach(MemberPresenceFilter.allCases) { filter in
                        presenceButton(filter)
                    }
                    Spacer(minLength: 0)
                    if memberID != nil {
                        Button(tr("Clear member selection", "Effacer la sélection du membre", "Rensa medlemsval"), systemImage: "xmark.circle") { resetSelection() }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                            .help(tr("Clear member selection", "Effacer la sélection du membre", "Rensa medlemsval"))
                    }
                }
            }
            .padding(18)

            Divider()
            ManagerTopology(
                details: details,
                members: Array(members.dropFirst(currentPage * membersPerPage).prefix(membersPerPage)),
                trace: selectedTrace,
                selectedMember: memberID,
                animatesNewRequests: !isDemo && details.online && traceID == nil && memberID == nil && page == nil,
                selectMember: selectMember
            )
            Divider()
            mapFooter
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Brand.rule).allowsHitTesting(false) }
    }

    private var snapshotTitle: String {
        if isDemo { return tr("Demonstration", "Démonstration", "Demonstration") }
        if !details.online, let snapshotDate {
            return tr("Last snapshot at \(snapshotDate.formatted(.dateTime.hour().minute()))", "Dernier relevé à \(snapshotDate.formatted(.dateTime.hour().minute()))", "Senaste ögonblicksbild \(snapshotDate.formatted(.dateTime.hour().minute()))")
        }
        if !details.online { return tr("Host offline", "Hôte hors ligne", "Värden offline") }
        return details.tracking == nil ? tr("Network tracking unavailable", "Suivi réseau indisponible", "Nätverksspårning otillgänglig") : tr("Host snapshot", "Relevé de l’hôte", "Värdens ögonblicksbild")
    }

    private var snapshotIcon: String {
        if isDemo { return "eye" }
        if !details.online { return "clock" }
        return details.tracking == nil ? "exclamationmark.circle" : "point.3.connected.trianglepath.dotted"
    }

    private var snapshotDescription: String {
        if !details.online { return tr("The host is offline. The data shown come from the last snapshot.", "L’hôte est hors ligne. Les données affichées viennent du dernier relevé.", "Värden är offline. Data kommer från senaste ögonblicksbilden.") }
        guard let tracking = details.tracking else { return snapshotTitle }
        return tr("Requests in progress and up to \(tracking.retained) finished requests for this workspace.", "Demandes en cours et jusqu’à \(tracking.retained) dernières demandes terminées pour cet espace.", "Pågående förfrågningar och upp till \(tracking.retained) avslutade för arbetsytan.")
    }

    private func presenceButton(_ filter: MemberPresenceFilter) -> some View {
        let count = details.members.count { filter.matches($0.presence) }
        let active = presence == filter
        return Button {
            presence = filter
            resetSelection()
        } label: {
            HStack(spacing: 6) {
                if let state = filter.state {
                    PresenceMark(presence: state)
                }
                Text(filter.title)
                Text(count, format: .number).monospacedDigit().foregroundStyle(Brand.muted)
            }
            .font(.caption.weight(active ? .semibold : .medium))
            .padding(.horizontal, 8).frame(minHeight: 28)
            .foregroundStyle(Brand.ink)
            .background(active ? Brand.accent.opacity(0.10) : Brand.surface, in: RoundedRectangle(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(active ? Brand.accent : Brand.rule) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("\(filter.title), \(count) members", "\(filter.title), \(count) membres", "\(filter.title), \(count) medlemmar"))
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var mapFooter: some View {
        HStack(spacing: 12) {
            if let trace = selectedTrace {
                Image(systemName: trace.symbol)
                    .foregroundStyle(trace.color).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(trace.routeDescription)
                        .font(.callout.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    Text(trace.label)
                        .font(.caption).foregroundStyle(Brand.muted).lineLimit(1).truncationMode(.middle)
                }
                .accessibilityElement(children: .combine)
            } else {
                Text(tr("Select a member or a journal line to examine its activity.", "Sélectionne un membre ou une ligne du journal pour examiner son activité.", "Välj en medlem eller en journalrad för att granska aktiviteten."))
                    .font(.callout).foregroundStyle(Brand.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if pageCount > 1 { pagination }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var pagination: some View {
        HStack(spacing: 8) {
            Button(tr("Previous members", "Membres précédents", "Föregående medlemmar"), systemImage: "chevron.left") { page = currentPage - 1 }
                .disabled(currentPage == 0)
            Text("\(currentPage + 1) / \(pageCount)")
                .font(.caption.monospacedDigit()).foregroundStyle(Brand.muted)
                .accessibilityLabel(tr("Members page \(currentPage + 1) of \(pageCount)", "Page membres \(currentPage + 1) sur \(pageCount)", "Medlemssida \(currentPage + 1) av \(pageCount)"))
            Button(tr("Next members", "Membres suivants", "Nästa medlemmar"), systemImage: "chevron.right") { page = currentPage + 1 }
                .disabled(currentPage + 1 == pageCount)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    private var journal: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Text(tr("Workspace journal", "Journal de l’espace", "Arbetsytans journal")).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 10)
                if traceID != nil {
                    Button(tr("Resume following", "Reprendre le suivi", "Fortsätt följa"), systemImage: "arrow.clockwise") {
                        traceID = nil
                        page = nil
                    }
                    .buttonStyle(.borderless)
                } else if selectedTrace != nil {
                    Label(tr("Latest activity", "Dernière activité", "Senaste aktivitet"), systemImage: "clock")
                        .font(.caption).foregroundStyle(Brand.muted)
                }
                feedControl
            }
            if let member = details.members.first(where: { $0.id == memberID }) {
                HStack(spacing: 8) {
                    Text(tr("Activity of \(member.name)", "Activité de \(member.name)", "Aktivitet för \(member.name)")).font(.callout.weight(.medium))
                    Button(tr("All members", "Tous les membres", "Alla medlemmar")) { resetSelection() }.buttonStyle(.borderless)
                }
            }
            if traces.isEmpty {
                Text(emptyMessage)
                    .font(.callout).foregroundStyle(Brand.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(15)
                    .background(Brand.surface, in: RoundedRectangle(cornerRadius: 10))
            } else {
                traceList
            }
        }
    }

    private var feedControl: some View {
        HStack(spacing: 2) {
            ForEach(ManagerFeed.allCases) { value in
                let active = feed == value
                Button {
                    feed = value
                } label: {
                    Text(value.title)
                        .font(.caption.weight(active ? .semibold : .medium))
                        .foregroundStyle(active ? Brand.accent : Brand.muted)
                        .padding(.horizontal, 10).frame(minHeight: 27)
                        .background(active ? Brand.surface : .clear, in: RoundedRectangle(cornerRadius: 5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Brand.canvas, in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Brand.rule).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Activity type", "Type d’activité", "Aktivitetstyp"))
    }

    private var emptyMessage: String {
        switch feed {
        case .requests where details.tracking == nil:
            tr("The host does not report network requests. See Decisions for the security journal.", "L’hôte ne fournit pas de relevé des demandes réseau. Consulte l’onglet Décisions pour le journal de sécurité.", "Värden rapporterar inte nätverksförfrågningar. Se Beslut för säkerhetsjournalen.")
        case .decisions where !details.monitoringAvailable:
            tr("The security journal is temporarily unavailable.", "Le journal de sécurité est temporairement indisponible.", "Säkerhetsjournalen är tillfälligt otillgänglig.")
        case .requests:
            tr("No request observed for the members shown.", "Aucune demande observée pour les membres affichés.", "Inga förfrågningar för de visade medlemmarna.")
        case .decisions:
            tr("No decision recorded for the members shown.", "Aucune décision enregistrée pour les membres affichés.", "Inga beslut för de visade medlemmarna.")
        }
    }

    private var traceList: some View {
        let visible = Array(traces.prefix(expanded ? traces.count : 8))
        return VStack(spacing: 0) {
            ForEach(Array(visible.enumerated()), id: \.element.id) { index, item in
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        traceID = item.id
                        page = nil
                    } label: {
                        traceRow(item)
                    }
                    .buttonStyle(HoverRow())
                    .accessibilityAddTraits(selectedTrace?.id == item.id ? .isSelected : [])
                    if traceID == item.id {
                        Text(item.explanation)
                            .font(.callout)
                            .foregroundStyle(Brand.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .padding(.leading, 39).padding(.trailing, 15).padding(.bottom, 11)
                            .reveal()
                    }
                    if item.id != visible.last?.id { Divider() }
                }
                .background(selectedTrace?.id == item.id ? Brand.accent.opacity(0.07) : .clear)
                .reveal(min(index, 4))
            }
            if traces.count > visible.count {
                Divider()
                HStack {
                    Button(tr("Show all \(traces.count) entries", "Afficher les \(traces.count) entrées", "Visa alla \(traces.count) poster")) { expanded = true }
                        .buttonStyle(.borderless)
                    Spacer()
                }
                .padding(12)
            }
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Brand.rule).allowsHitTesting(false) }
    }

    private func traceRow(_ item: ManagerTrace) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .font(.system(size: 12, weight: .medium)).foregroundStyle(item.color)
                .frame(width: 14).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.label)
                    .font(item.isDecision ? .system(.callout, design: .monospaced) : .callout.weight(.medium))
                    .lineLimit(1).truncationMode(.middle)
                Text(item.context).font(.caption).foregroundStyle(Brand.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(item.status)
                .font(.caption.weight(.medium))
                .foregroundStyle(item.color)
            Text(item.date, format: .dateTime.hour().minute().second())
                .font(.caption.monospacedDigit()).foregroundStyle(Brand.muted)
                .frame(minWidth: 75, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private func selectMember(_ id: String) {
        memberID = memberID == id ? nil : id
        traceID = nil
        page = nil
        expanded = false
    }

    private func resetSelection() {
        memberID = nil
        traceID = nil
        page = nil
        expanded = false
    }
}

private enum ManagerFeed: String, CaseIterable, Identifiable {
    case requests = "Demandes"
    case decisions = "Décisions"
    var id: Self { self }
    var title: String {
        self == .requests ? tr("Requests", "Demandes", "Förfrågningar") : tr("Decisions", "Décisions", "Beslut")
    }
}

private enum MemberPresenceFilter: CaseIterable, Identifiable {
    case all, online, offline, unknown
    var id: Self { self }

    var state: Presence? {
        switch self {
        case .all: nil
        case .online: .online
        case .offline: .offline
        case .unknown: .unknown
        }
    }

    var title: String {
        state?.title ?? tr("All members", "Tous les membres", "Alla medlemmar")
    }

    func matches(_ presence: Presence) -> Bool {
        state == nil || state == presence
    }
}

enum ManagerTrace: Identifiable {
    case request(WorkspaceRequest)
    case decision(SyncEvent)

    var id: String {
        switch self {
        case let .request(request): "request:\(request.id)"
        case let .decision(event): "decision:\(event.id)"
        }
    }

    var memberID: String {
        switch self {
        case let .request(request): request.memberID
        case let .decision(event): event.memberID
        }
    }

    var actor: String {
        switch self {
        case let .request(request): request.actor
        case let .decision(event): event.actor
        }
    }

    var date: Date {
        switch self {
        case let .request(request): request.date
        case let .decision(event): event.date
        }
    }

    var isDecision: Bool {
        if case .decision = self { return true }
        return false
    }

    var label: String {
        switch self {
        case let .request(request): request.title
        case let .decision(event): event.path
        }
    }

    var destination: String {
        switch self {
        case let .request(request):
            switch request.target {
            case .gate: tr("Gate", "Contrôle", "Grind")
            case .database: tr("Database", "Base de données", "Databas")
            case .storage: tr("Storage", "Stockage", "Lagring")
            }
        case let .decision(event):
            event.committed ? tr("Shared files", "Fichiers partagés", "Delade filer") : tr("Gate", "Contrôle", "Grind")
        }
    }

    var context: String {
        "\(actor) · \(destination)"
    }

    var routeDescription: String {
        switch self {
        case let .request(request):
            "\(actor) → \(destination) · \(requestState(request))"
        case let .decision(event):
            "\(actor) → \(destination) · \(event.title)"
        }
    }

    var status: String {
        switch self {
        case let .request(request): requestState(request)
        case let .decision(event): event.title
        }
    }

    var color: Color {
        switch self {
        case let .request(request):
            if let code = request.status, code >= 400 { Brand.status(.block).foreground }
            else if request.inProgress { Brand.accent }
            else if request.status == nil { Brand.status(.review).foreground }
            else { Brand.muted }  // finished: cobalt stays for requests in flight
        case let .decision(event):
            if event.committed { Brand.status(.allow).foreground }
            else if event.kind == .block { Brand.status(.block).foreground }
            else { Brand.status(.review).foreground }
        }
    }

    var symbol: String {
        switch self {
        case let .request(request):
            if request.inProgress { "arrow.clockwise.circle" }
            else if let code = request.status, code < 400 { "checkmark.circle" }
            else { "exclamationmark.circle" }
        case let .decision(event):
            if event.committed { "checkmark.circle" }
            else if event.kind == .block { "xmark.circle" }
            else { "pause.circle" }
        }
    }

    var explanation: String {
        switch self {
        case let .request(request):
            let started = request.date.formatted(.dateTime.hour().minute().second())
            guard let finishedAt = request.finishedAt else { return tr("Started at \(started). Waiting for the host.", "Début à \(started). Réponse de l’hôte attendue.", "Startade \(started). Väntar på värden.") }
            let elapsed = Duration.milliseconds(Int(max(0, finishedAt - request.startedAt)))
                .formatted(.units(allowed: [.seconds, .milliseconds], width: .abbreviated, maximumUnitCount: 2))
            let result = if let code = request.status { tr("HTTP response \(code)", "Réponse HTTP \(code)", "HTTP-svar \(code)") } else { tr("Connection interrupted", "Connexion interrompue", "Anslutningen avbröts") }
            let note = request.kind == .changes || request.kind == .upload
                ? tr(" Publication of the changes is shown in Decisions.", " La publication des changements est indiquée dans Décisions.", " Publiceringen av ändringarna visas under Beslut.") : ""
            return tr("Started at \(started). \(result) after \(elapsed).\(note)", "Début à \(started). \(result) après \(elapsed).\(note)", "Startade \(started). \(result) efter \(elapsed).\(note)")
        case let .decision(event):
            let metadata = [
                event.policyRule.map { tr("Rule \($0)", "Règle \($0)", "Regel \($0)") },
                event.detectorVerdict.map { tr("Assessment (\(DecisionEvent.verdictTitle($0).lowercased()))", "Évaluation (\(DecisionEvent.verdictTitle($0).lowercased()))", "Bedömning (\(DecisionEvent.verdictTitle($0).lowercased()))") },
                event.latency.map { "\($0) ms" }
            ].compactMap { $0 }.joined(separator: " · ")
            return metadata.isEmpty ? event.reason : event.reason + "\n" + metadata
        }
    }

    private func requestState(_ request: WorkspaceRequest) -> String {
        if request.inProgress { return tr("In progress", "En cours", "Pågår") }
        if let code = request.status { return code < 400 ? tr("Response received", "Réponse reçue", "Svar mottaget") : tr("HTTP error \(code)", "Erreur HTTP \(code)", "HTTP-fel \(code)") }
        return tr("Interrupted", "Interrompue", "Avbruten")
    }
}
