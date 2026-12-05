import AppKit
import Foundation
import Observation

enum NavSection: CaseIterable, Identifiable {
    case organisation, security, observability, administration
    var id: Self { self }

    var title: String {
        switch self {
        case .organisation: tr("Workspace", "Espace", "Arbetsyta")
        case .security: tr("Security", "Sécurité", "Säkerhet")
        case .observability: tr("Observability", "Observabilité", "Observerbarhet")
        case .administration: tr("Administration", "Administration", "Administration")
        }
    }

    /// Only the tabs that show something distinct; their siblings open as segments inside them.
    var items: [Destination] { Destination.allCases.filter { $0.section == self && $0.navParent == $0 } }
}

enum Destination: String, CaseIterable, Identifiable, Hashable {
    case overview, workspaces, members, agents
    case policy, approvals, incidents, gateway, dataAccess
    case topology, activity, audit, analytics
    case orgSettings, integrations, account

    var id: Self { self }

    /// Screens that share one shape live under a single sidebar entry, switched by segments.
    var navParent: Destination {
        switch self {
        case .approvals, .incidents: .approvals
        case .activity, .audit, .analytics: .audit
        case .orgSettings, .integrations, .gateway: .orgSettings
        case .members, .agents: .members
        case .workspaces, .overview: .overview
        case .account: .orgSettings
        default: self
        }
    }

    var segments: [Destination] {
        switch navParent {
        case .overview: [.overview, .workspaces]
        case .approvals: [.approvals, .incidents]
        case .audit: [.audit, .activity, .analytics]
        case .orgSettings: [.orgSettings, .integrations, .gateway, .account]
        default: []
        }
    }

    var navTitle: String {
        switch self {
        case .approvals: tr("Decisions", "Décisions", "Beslut")
        case .audit: tr("Journal", "Journal", "Journal")
        case .orgSettings: tr("Settings", "Réglages", "Inställningar")
        case .dataAccess: tr("Files & Access", "Fichiers et accès", "Filer och åtkomst")
        case .topology: tr("Network", "Réseau", "Nätverk")
        default: title
        }
    }

    var segmentTitle: String {
        switch self {
        case .overview: tr("Overview", "Vue d’ensemble", "Översikt")
        case .workspaces: tr("Workspaces", "Espaces de travail", "Arbetsytor")
        case .approvals: tr("Held for review", "En attente", "Väntar på granskning")
        case .incidents: tr("Blocked", "Bloqués", "Blockerade")
        case .activity: tr("Transfers", "Transferts", "Överföringar")
        case .audit: tr("Audit log", "Journal d’audit", "Granskningslogg")
        case .analytics: tr("Analytics", "Analyses", "Analys")
        case .orgSettings: tr("Workspace", "Espace", "Arbetsyta")
        case .integrations: tr("Integrations", "Intégrations", "Integrationer")
        case .gateway: tr("LLM Gateway", "Passerelle LLM", "LLM-gateway")
        case .account: tr("Account", "Compte", "Konto")
        default: title
        }
    }

    var section: NavSection {
        switch self {
        case .overview, .workspaces, .members, .agents: .organisation
        case .policy, .approvals, .incidents, .gateway, .dataAccess: .security
        case .topology, .activity, .audit, .analytics: .observability
        case .orgSettings, .integrations, .account: .administration
        }
    }

    var title: String {
        switch self {
        case .overview: tr("Security Overview", "Vue de sécurité", "Säkerhetsöversikt")
        case .workspaces: tr("Workspaces", "Espaces de travail", "Arbetsytor")
        case .members: tr("Members & Teams", "Membres et équipes", "Medlemmar och team")
        case .agents: tr("AI Agents", "Agents IA", "AI-agenter")
        case .policy: tr("Policy Builder", "Politique de publication", "Policyverktyg")
        case .approvals: tr("Approvals", "Approbations", "Godkännanden")
        case .incidents: tr("Incidents", "Incidents", "Incidenter")
        case .gateway: tr("LLM Gateway", "Passerelle LLM", "LLM-gateway")
        case .dataAccess: tr("Data Access", "Accès aux données", "Dataåtkomst")
        case .topology: tr("Network Topology", "Topologie réseau", "Nätverkstopologi")
        case .activity: tr("Activity", "Activité", "Aktivitet")
        case .audit: tr("Audit Logs", "Journal d’audit", "Granskningslogg")
        case .analytics: tr("Analytics", "Analyses", "Analys")
        case .orgSettings: tr("Organisation Settings", "Réglages", "Inställningar")
        case .integrations: tr("Integrations", "Intégrations", "Integrationer")
        case .account: tr("My Account", "Mon compte", "Mitt konto")
        }
    }

    var symbol: String {
        switch self {
        case .overview: "shield.lefthalf.filled"
        case .workspaces: "square.stack.3d.up"
        case .members: "person.2"
        case .agents: "cpu"
        case .policy: "checklist"
        case .approvals: "signature"
        case .incidents: "exclamationmark.octagon"
        case .gateway: "point.3.filled.connected.trianglepath.dotted"
        case .dataAccess: "folder.badge.person.crop"
        case .topology: "point.3.connected.trianglepath.dotted"
        case .activity: "arrow.left.arrow.right"
        case .audit: "list.bullet.rectangle"
        case .analytics: "chart.bar.xaxis"
        case .orgSettings: "gearshape"
        case .integrations: "puzzlepiece.extension"
        case .account: "person.crop.circle"
        }
    }

    /// Controls that act on the open workspace rather than on the whole organisation.
    var workspaceScoped: Bool {
        ![.workspaces, .gateway, .integrations, .account].contains(self)
    }
}

/// The LLM Security Gateway (feature/llm-security-gateway) answers GET /healthz without credentials.
/// Nothing here is inferred: no answer means not running.
@Observable
final class GatewayMonitor {
    nonisolated struct Health: Decodable {
        let ok: Bool
        let policy_version: String?
        let providers: [String: String]?
    }

    enum State {
        case unchecked, notRunning(String), healthy(Health), failing(Health?)
    }

    private(set) var state = State.unchecked
    private(set) var checked: Date?

    static var address: URL {
        let value = ProcessInfo.processInfo.environment["INVARIANT_GATEWAY_URL"]
            ?? UserDefaults.standard.string(forKey: "invariant.gatewayURL")
            ?? "http://127.0.0.1:18480"
        return URL(string: value) ?? URL(string: "http://127.0.0.1:18480")!
    }

    func refresh() async {
        var request = URLRequest(url: Self.address.appendingPathComponent("healthz"), timeoutInterval: 2)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let health = try? JSONDecoder().decode(Health.self, from: data)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            state = code == 200 && health?.ok == true ? .healthy(health!) : .failing(health)
        } catch is CancellationError {
            return
        } catch {
            state = .notRunning(describe(error))
        }
        checked = Date()
    }
}

struct ShellToast: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let detail: String
    var destination: Destination? = nil
    var state: Custody = .held
}

/// The app's single source of state: the workspace bridge, the security host of the open workspace,
/// the gateway probe, navigation and transient feedback.
@Observable
final class ShellModel {
    let workspace = WorkspaceModel()
    let gateway = GatewayMonitor()
    var destination = Destination.overview
    var search = ""
    var setup: WorkspaceMode?
    var joiningOffer: NearbyInvitation?
    var showsNearby = false
    var confirmStop = false
    var toast: ShellToast?
    private(set) var host: Host?
    private(set) var policy: PolicyOverview?
    private(set) var policyProblem: String?
    private(set) var loadedOnce = false
    /// Events and held changes the admin has had on screen; anything else stays lit.
    var seen: Set<String> = []
    private var hostID: String?
    private var knownPending: Set<String>?
    private var ticks = 0

    var space: Workspace? { workspace.selected }
    var details: WorkspaceDetails? { workspace.details }
    var overview: Overview? { host?.overview }
    var isOwner: Bool { details?.manager == true || overview?.admin == true }
    var canAct: Bool { isOwner && host?.problem == nil && !(host?.busy ?? true) }
    var pending: [DecisionEvent] {
        (host?.events ?? []).filter { $0.pending != nil }.sorted { ($0.pending?.expires ?? 0) < ($1.pending?.expires ?? 0) }
    }
    var stopped: Bool { overview?.stopped == true || details?.gate == "stopped" }
    var you: WorkspaceMember? { details?.members.first { $0.you } }

    func run() async {
        while !Task.isCancelled {
            await tick()
            do { try await Task.sleep(for: .seconds(2)) } catch { break }
        }
    }

    private func tick() async {
        ticks += 1
        if !workspace.demo {
            await workspace.refresh()
            await workspace.refreshNearby()
            await workspace.refreshFiles()
        }
        // First tick: reopen the workspace that was open when the app quit, if it is still on this Mac.
        if !loadedOnce, workspace.selected == nil,
           let last = UserDefaults.standard.string(forKey: "invariant.lastWorkspace"),
           let space = workspace.spaces.first(where: { $0.id == last }) {
            await workspace.open(space)
        }
        syncHost()
        if let host {
            await host.refresh()
            noticePending()
        }
        if ticks % 5 == 1 { await refreshPolicy() }
        if ticks % 5 == 1 { await gateway.refresh() }
        NSApp.dockTile.badgeLabel = pending.isEmpty ? nil : String(pending.count)
        loadedOnce = true
    }

    func open(_ space: Workspace) async {
        UserDefaults.standard.set(space.id, forKey: "invariant.lastWorkspace")
        await workspace.open(space)
        syncHost()
        await host?.refresh()
        await refreshPolicy()
    }

    func openDemo() {
        workspace.openDemo()
        syncHost()
        policy = nil
        policyProblem = nil
    }

    func closeWorkspace() {
        UserDefaults.standard.removeObject(forKey: "invariant.lastWorkspace")
        workspace.showSpaces()
        syncHost()
    }

    func refreshPolicy() async {
        guard let space, !workspace.demo, isOwner else {
            policy = nil
            policyProblem = nil
            return
        }
        do {
            policy = try await workspace.workspacePolicy(for: space.id)
            policyProblem = nil
        } catch {
            policyProblem = describe(error)
        }
    }

    func emergencyStop(_ on: Bool) async {
        guard let host else { return }
        await host.suspend("*", on)
        await tick()  // show the new gate state now, not on the next poll
        if let error = host.actionError {
            toast = ShellToast(title: tr("The host refused the stop", "L’hôte a refusé l’arrêt", "Värden nekade stoppet"),
                               detail: error, state: .sealed)
        } else {
            toast = on
                ? ShellToast(title: tr("Publication stopped", "Publication arrêtée", "Publicering stoppad"),
                             detail: tr("Every new change is held until an owner restores publication.",
                                        "Chaque nouvelle modification est retenue jusqu’à la reprise par un responsable.",
                                        "Varje ny ändring hålls kvar tills en ägare återupptar publiceringen."),
                             state: .sealed)
                : ShellToast(title: tr("Publication restored", "Publication rétablie", "Publicering återupptagen"),
                             detail: tr("Changes go through the gate again. Earlier approvals must be resubmitted.",
                                        "Les modifications repassent par le contrôle. Les anciennes approbations doivent être renvoyées.",
                                        "Ändringar går genom grinden igen. Tidigare godkännanden måste skickas på nytt."),
                             state: .live)
        }
    }

    private func syncHost() {
        let id = workspace.demo ? nil : space?.id
        guard id != hostID else { return }
        hostID = id
        knownPending = nil
        seen = []
        guard let id else {
            host = nil
            return
        }
        let model = workspace
        host = Host(
            reader: { try await model.securityOverview(for: id) },
            writer: { action, body in try await model.securityAction(action, fields: body, for: id) }
        )
    }

    /// First answer: everything already there counts as seen. Later: new held changes raise a toast and stay lit.
    private func noticePending() {
        guard let overview = host?.overview else { return }
        let ids = Set(pending.map(\.id))
        if knownPending == nil {
            seen.formUnion(host?.events.map(\.id) ?? [])
        } else if let first = pending.first(where: { !(knownPending ?? []).contains($0.id) }) {
            toast = ShellToast(
                title: tr("Change awaiting signature", "Modification à signer", "Ändring väntar på signatur"),
                detail: "\(first.actor) · \(first.path)",
                destination: .approvals
            )
        }
        knownPending = ids
        _ = overview
    }
}
