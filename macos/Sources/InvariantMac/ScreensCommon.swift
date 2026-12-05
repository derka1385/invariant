import AppKit
import SwiftUI

struct DetailView: View {
    @Bindable var shell: ShellModel

    var body: some View {
        VStack(spacing: 0) {
            if !shell.destination.segments.isEmpty {
                Picker("", selection: $shell.destination) {
                    ForEach(shell.destination.segments) { Text($0.segmentTitle).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28).padding(.top, 16)
            }
            page.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder private var page: some View {
        switch shell.destination {
        case .overview: OverviewScreen(shell: shell)
        case .workspaces: WorkspacesScreen(shell: shell)
        case .members: MembersScreen(shell: shell)
        case .agents: AgentsScreen(shell: shell)
        case .policy: PolicyScreen(shell: shell)
        case .approvals: ApprovalsScreen(shell: shell)
        case .incidents: IncidentsScreen(shell: shell)
        case .gateway: GatewayScreen(shell: shell)
        case .dataAccess: DataAccessScreen(shell: shell)
        case .topology: TopologyScreen(shell: shell)
        case .activity: ActivityScreen(shell: shell)
        case .audit: AuditScreen(shell: shell)
        case .analytics: AnalyticsScreen(shell: shell)
        case .orgSettings: SettingsScreen(shell: shell)
        case .integrations: IntegrationsScreen(shell: shell)
        case .account: AccountScreen(shell: shell)
        }
    }
}

/// The page frame every screen shares: one spacing rhythm, a readable maximum width, top-left anchored.
struct Screen<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .padding(.horizontal, 28)
                .padding(.top, 22)
                .padding(.bottom, 36)
                .frame(maxWidth: 1360, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollContentBackground(.hidden)
    }
}

/// Shown on workspace-scoped screens when no workspace is open.
struct NeedsWorkspace: View {
    @Bindable var shell: ShellModel
    let destination: Destination

    var body: some View {
        Screen {
            PageHeader(title: destination.title, subtitle: destination.guide)
            ModuleStatus(
                kind: .needsWorkspace,
                title: tr("Open a workspace to see this register", "Ouvre un espace pour voir ce registre", "Öppna en arbetsyta för att se registret"),
                detail: shell.workspace.spaces.isEmpty
                    ? tr("This Mac is not part of any workspace yet. Create one for your team, join one with an invitation, or explore the demonstration with sample data.",
                         "Ce Mac ne fait encore partie d’aucun espace. Crée-en un pour ton équipe, rejoins-en un avec une invitation, ou explore la démonstration avec des données d’exemple.",
                         "Den här Macen ingår inte i någon arbetsyta än. Skapa en för teamet, gå med via en inbjudan eller utforska demonstrationen med exempeldata.")
                    : tr("Choose a workspace from the switcher at the top of the sidebar.",
                         "Choisis un espace dans le sélecteur en haut de la barre latérale.",
                         "Välj en arbetsyta i väljaren högst upp i sidofältet.")
            )
            HStack(spacing: Space.s) {
                ForEach(shell.workspace.spaces.prefix(4)) { space in
                    Button(space.name, systemImage: "square.stack.3d.up") { Task { await shell.open(space) } }
                }
                Button(tr("Create a workspace", "Créer un espace", "Skapa en arbetsyta")) { shell.setup = .create }
                Button(tr("Join with an invitation", "Rejoindre avec une invitation", "Gå med via inbjudan")) { shell.setup = .join }
                Button(tr("Open demonstration", "Ouvrir la démonstration", "Öppna demonstration")) { shell.openDemo() }
            }
            .controlSize(.large)
        }
    }
}

/// Case-insensitive match of the toolbar search against any of the given fields.
func matches(_ query: String, _ fields: String?...) -> Bool {
    let needle = query.trimmingCharacters(in: .whitespaces)
    guard !needle.isEmpty else { return true }
    return fields.contains { $0?.localizedCaseInsensitiveContains(needle) == true }
}

extension Date {
    var clock: String { formatted(.dateTime.hour().minute().second().locale(AppLanguage.resolved.locale)) }
}

/// A held change: the signature line. Approving stamps the row before the host's answer removes it.
struct HeldChangeRow: View {
    let event: DecisionEvent
    @Bindable var shell: ShellModel
    @State private var expanded = false
    @State private var stamp: (String, Bool)?
    @State private var signing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lit: Bool { !shell.seen.contains(event.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: Space.m) {
                Image(systemName: Custody.held.symbol).font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Custody.held.tint).frame(width: 12).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: Space.s) {
                        Text(event.path).font(Typo.mono).lineLimit(1).truncationMode(.middle)
                        if stamp == nil {
                            Tag(text: signing ? tr("Signing…", "Signature…", "Signerar…") : tr("Held", "Retenue", "Kvarhållen"),
                                state: signing ? .idle : .held)
                        }
                    }
                    HStack(spacing: 6) {
                        Text(event.actor).font(Typo.small.weight(.medium))
                        Text("·").foregroundStyle(Brand.faint)
                        Text(event.reason).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                        if event.groupSize > 1 {
                            Tag(text: tr("\(event.groupSize) linked", "\(event.groupSize) liées", "\(event.groupSize) länkade"))
                        }
                    }
                }
                Spacer(minLength: Space.s)
                if let pending = event.pending {
                    Text(tr("until ", "jusqu’à ", "till ") + Date(timeIntervalSince1970: pending.expires / 1000).formatted(.dateTime.hour().minute()))
                        .font(Typo.caption.monospacedDigit()).foregroundStyle(Brand.muted)
                        .help(tr("Time left before this request expires", "Temps restant avant expiration", "Tid kvar innan begäran går ut"))
                }
                if pending?.diff != nil {
                    Button(expanded ? tr("Hide diff", "Masquer le diff", "Dölj diff") : tr("Diff", "Diff", "Diff"),
                           systemImage: expanded ? "chevron.up" : "chevron.down") {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { expanded.toggle() }
                    }
                    .labelStyle(.titleAndIcon).buttonStyle(.borderless).font(Typo.small)
                }
                actions
            }
            .padding(.horizontal, Space.m).padding(.vertical, 10)
            .fixedSize(horizontal: false, vertical: true)

            if expanded, let diff = pending?.diff {
                ScrollView(.vertical) {
                    Text(diff).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(Space.m)
                }
                .frame(maxHeight: 220)
                .background(Brand.canvas)
                .overlay(alignment: .top) { Rule() }
                .transition(.opacity)
            }
        }
        .background(lit ? Brand.cobalt.opacity(0.09) : .clear)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: lit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(event.actor), \(event.path), " + tr("awaiting signature", "à signer", "väntar på signatur"))
    }

    private var pending: Overview.Pending? { event.pending }

    @ViewBuilder
    private var actions: some View {
        if let stamp {
            Tag(text: stamp.0, state: stamp.1 ? .live : .sealed, filled: false)
                .transition(reduceMotion ? .opacity : .scale(scale: 1.4).combined(with: .opacity))
        } else if pending?.approvable == false {
            Tag(text: tr("Not approvable", "Non approuvable", "Kan ej godkännas"), state: .sealed)
                .help(tr("The policy forbids approving this change.", "La politique interdit d’approuver ce changement.",
                         "Policyn tillåter inte att ändringen godkänns."))
        } else {
            HStack(spacing: 6) {
                Button(tr("Reject", "Rejeter", "Avvisa")) { sign(false) }
                    .buttonStyle(.bordered)
                Button(tr("Approve", "Approuver", "Godkänn")) { sign(true) }
                    .buttonStyle(.borderedProminent).tint(Brand.cobalt)
            }
            .controlSize(.small)
            .disabled(!shell.canAct)
            .help(shell.canAct ? "" : tr("Only the workspace owner can sign held changes.",
                                         "Seul le responsable de l’espace peut signer.",
                                         "Endast ägaren kan signera kvarhållna ändringar."))
        }
    }

    private func sign(_ approve: Bool) {
        guard let host = shell.host else { return }
        signing = true
        shell.seen.insert(event.id)
        Task {
            if approve { await host.approve(event.id) } else { await host.reject(event.id) }
            signing = false
            if host.actionError == nil {
                // Stamp only once the host has recorded the answer.
                withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.3)) {
                    stamp = approve ? (tr("Approved", "Approuvée", "Godkänd"), true) : (tr("Rejected", "Rejetée", "Avvisad"), false)
                }
            } else if let error = host.actionError {
                shell.toast = ShellToast(title: tr("The host refused the signature", "L’hôte a refusé la signature", "Värden nekade signaturen"),
                                         detail: error, state: .sealed)
            }
        }
    }
}

/// One decision from the host's journal (live) or the demonstration snapshot.
struct DecisionLine: View {
    let event: SyncEvent
    var lit = false

    private var state: Custody {
        if event.committed { return .live }
        return event.kind == .block ? .sealed : .held
    }

    var body: some View {
        HStack(spacing: Space.m) {
            Image(systemName: state.symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(state.tint)
                .frame(width: 12).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.path).font(Typo.mono).lineLimit(1).truncationMode(.middle)
                Text("\(event.actor) · \(event.title)").font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
            }
            Spacer(minLength: Space.s)
            if let rule = event.policyRule { Tag(text: rule) }
            Text(event.date.clock).font(Typo.caption.monospacedDigit()).foregroundStyle(Brand.muted)
                .frame(minWidth: 62, alignment: .trailing)
        }
        .padding(.horizontal, Space.m).padding(.vertical, 9)
        .background(lit ? Brand.cobalt.opacity(0.09) : .clear)
        .accessibilityElement(children: .combine)
    }
}

/// A single ruled strip of stamped facts. Not KPI tiles: each cell is a label and a custody state.
struct FactStrip: View {
    struct Cell: Identifiable {
        let label: String
        let value: String
        let state: Custody
        var id: String { label }
    }

    let cells: [Cell]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { content(dividers: true) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 0)], alignment: .leading, spacing: 0) {
                content(dividers: false)
            }
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: Space.radius))
        .overlay { RoundedRectangle(cornerRadius: Space.radius).strokeBorder(Brand.rule).allowsHitTesting(false) }
    }

    @ViewBuilder
    private func content(dividers: Bool) -> some View {
        ForEach(Array(cells.enumerated()), id: \.element.id) { index, cell in
            VStack(alignment: .leading, spacing: 7) {
                Text(cell.label.uppercased()).font(Typo.label).tracking(0.8).foregroundStyle(Brand.muted)
                StateLabel(state: cell.state, text: cell.value)
                    .contentTransition(.opacity)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(minWidth: 150, maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .trailing) {
                if dividers && index < cells.count - 1 { Rectangle().fill(Brand.rule).frame(width: 1) }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// Facts derived from the open workspace, shared by Overview and Settings.
extension ShellModel {
    var factCells: [FactStrip.Cell] {
        guard let details else { return [] }
        let gate: (String, Custody) = !details.online
            ? (tr("Host offline", "Hôte hors ligne", "Värden offline"), .unavailable)
            : details.gate == "ready" ? (details.gateTitle, details.mock ? .info : .live)
            : details.gate == "stopped" ? (details.gateTitle, .sealed) : (details.gateTitle, .held)
        let policyCell: (String, Custody) = {
            if workspace.demo { return (tr("Demonstration", "Démonstration", "Demonstration"), .info) }
            if !isOwner { return (tr("Visible to owners", "Visible des responsables", "Synlig för ägare"), .idle) }
            guard let policy else {
                return policyProblem == nil ? (tr("Reading…", "Lecture…", "Läser…"), .idle)
                    : (tr("Unavailable", "Indisponible", "Otillgänglig"), .unavailable)
            }
            switch policy.status {
            case .active: return (tr("Revision \(policy.revision) · active", "Révision \(policy.revision) · active", "Revision \(policy.revision) · aktiv"), .live)
            case .revoked: return (tr("Revoked · blocking", "Révoquée · blocage", "Återkallad · blockerar"), .sealed)
            case .unconfigured: return (tr("Host default rules", "Règles de l’hôte", "Värdens standardregler"), .idle)
            }
        }()
        let detector: Custody = details.mock ? .info
            : ["local", "external"].contains(details.detectorLocation ?? "") ? .live : .idle
        let online = details.members.count { $0.presence == .online }
        return [
            .init(label: tr("Gate", "Contrôle", "Grind"), value: gate.0, state: gate.1),
            .init(label: tr("Policy", "Politique", "Policy"), value: policyCell.0, state: policyCell.1),
            .init(label: tr("Risk detector", "Détecteur de risque", "Riskdetektor"), value: details.detectorTitle, state: detector),
            .init(label: tr("Publication", "Publication", "Publicering"),
                  value: stopped ? tr("Stopped", "Arrêtée", "Stoppad") : tr("Open", "Ouverte", "Öppen"),
                  state: stopped ? .sealed : .live),
            .init(label: tr("Members online", "Membres en ligne", "Medlemmar online"),
                  value: details.online ? "\(online) / \(details.members.count)" : tr("Not verified", "Non vérifié", "Ej verifierat"),
                  state: details.online && online > 0 ? .live : .idle)
        ]
    }
}
