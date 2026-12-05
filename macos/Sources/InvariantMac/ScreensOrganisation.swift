import AppKit
import SwiftUI

// MARK: - Security Overview

struct OverviewScreen: View {
    @Bindable var shell: ShellModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let space = shell.space, let details = shell.details {
            Screen {
                PageHeader(
                    title: tr("Security Overview", "Vue de sécurité", "Säkerhetsöversikt"),
                    subtitle: tr("What needs a signature now, and whether the gate is enforcing policy for \(space.name).",
                                 "Ce qui attend une signature, et si le contrôle applique la politique pour \(space.name).",
                                 "Vad som väntar på signatur och om grinden tillämpar policyn för \(space.name)."),
                    scope: .workspace(space.name)
                ) {
                    if shell.workspace.demo {
                        Tag(text: tr("Sample data", "Données d’exemple", "Exempeldata"), state: .info)
                    }
                }
                if let problem = shell.host?.problem { Notice(text: problem) }
                if let error = shell.workspace.error { Notice(text: error) }
                FactStrip(cells: shell.factCells)

                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 20) {
                        mainColumn(details).frame(minWidth: 560)
                        sideColumn(details).frame(width: 300)
                    }
                    VStack(alignment: .leading, spacing: 20) {
                        mainColumn(details)
                        sideColumn(details)
                    }
                }
            }
            .task(id: shell.pending.map(\.id)) {
                try? await Task.sleep(for: .seconds(4))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) {
                    shell.seen.formUnion(shell.pending.map(\.id))
                    shell.seen.formUnion(details.events.prefix(8).map(\.id))
                }
            }
        } else if shell.space != nil {
            Screen {
                PageHeader(title: tr("Security Overview", "Vue de sécurité", "Säkerhetsöversikt"),
                           subtitle: tr("Reading the workspace from the host…", "Lecture de l’espace auprès de l’hôte…", "Läser arbetsytan från värden…"))
                RegisterLoading(lines: 5)
            }
        } else {
            NeedsWorkspace(shell: shell, destination: .overview,
                           purpose: tr("Held changes, gate state and the latest decisions for one workspace.",
                                       "Modifications retenues, état du contrôle et dernières décisions d’un espace.",
                                       "Kvarhållna ändringar, grindens status och de senaste besluten för en arbetsyta."))
        }
    }

    @ViewBuilder
    private func mainColumn(_ details: WorkspaceDetails) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Register(title: tr("Awaiting signature", "À signer", "Väntar på signatur"),
                     count: shell.host == nil ? nil : shell.pending.count) {
                if shell.pending.count > 3 {
                    Button(tr("All approvals", "Toutes les approbations", "Alla godkännanden")) { shell.destination = .approvals }
                        .buttonStyle(.link).font(Typo.small)
                }
            } content: {
                if shell.workspace.demo {
                    RegisterEmpty(title: tr("Approvals need a live host", "Les approbations nécessitent un hôte connecté", "Godkännanden kräver en ansluten värd"),
                                  detail: tr("The demonstration has no host to sign with. Open a real workspace to answer held changes.",
                                             "La démonstration n’a pas d’hôte. Ouvre un vrai espace pour répondre aux modifications retenues.",
                                             "Demonstrationen har ingen värd. Öppna en riktig arbetsyta för att besvara kvarhållna ändringar."),
                                  symbol: "signature")
                } else if shell.host?.overview == nil && shell.host?.problem == nil {
                    RegisterLoading(lines: 2)
                } else if shell.pending.isEmpty {
                    RegisterEmpty(title: tr("No change is waiting", "Aucune modification en attente", "Ingen ändring väntar"),
                                  detail: tr("Changes the policy sends to review land here, ranked by expiry. You will also get a notification.",
                                             "Les modifications que la politique met en revue arrivent ici, triées par expiration. Une notification t’avertit aussi.",
                                             "Ändringar som policyn skickar till granskning hamnar här, sorterade efter utgång. Du får också en avisering."),
                                  symbol: "checkmark.seal")
                } else {
                    ForEach(shell.pending.prefix(5)) { event in
                        HeldChangeRow(event: event, shell: shell)
                            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity.animation(.easeOut(duration: 0.12))))
                        if event.id != shell.pending.prefix(5).last?.id { Rule() }
                    }
                }
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.1), value: shell.pending.map(\.id))

            Register(title: tr("Latest decisions", "Dernières décisions", "Senaste beslut"), count: details.events.count) {
                Button(tr("Audit log", "Journal d’audit", "Granskningslogg")) { shell.destination = .audit }
                    .buttonStyle(.link).font(Typo.small)
            } content: {
                if !details.monitoringAvailable && !shell.workspace.demo {
                    RegisterEmpty(title: tr("Decision journal unavailable", "Journal des décisions indisponible", "Beslutsjournal otillgänglig"),
                                  detail: tr("The host did not return its journal. Members may not see it.",
                                             "L’hôte n’a pas renvoyé son journal. Les membres peuvent ne pas y avoir accès.",
                                             "Värden returnerade ingen journal. Medlemmar kanske inte har åtkomst."))
                } else if details.events.isEmpty {
                    RegisterEmpty(title: tr("No decision recorded yet", "Aucune décision enregistrée", "Inga beslut registrerade än"),
                                  detail: tr("Each change a member publishes is checked by the policy, then appears here.",
                                             "Chaque modification publiée est vérifiée par la politique, puis apparaît ici.",
                                             "Varje publicerad ändring kontrolleras av policyn och visas sedan här."))
                } else {
                    let events = Array(details.events.prefix(8))
                    ForEach(events) { event in
                        DecisionLine(event: event, lit: !shell.workspace.demo && shell.host != nil && !shell.seen.contains(event.id))
                        if event.id != events.last?.id { Rule() }
                    }
                }
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.1), value: details.events.map(\.id))
        }
    }

    @ViewBuilder
    private func sideColumn(_ details: WorkspaceDetails) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Register(title: tr("Members", "Membres", "Medlemmar"), count: details.members.count) {
                ForEach(details.members.prefix(8)) { member in
                    MemberLine(member: member, online: details.online)
                    if member.id != details.members.prefix(8).last?.id { Rule() }
                }
                if details.members.count > 8 {
                    Rule()
                    Button(tr("All \(details.members.count) members", "Les \(details.members.count) membres", "Alla \(details.members.count) medlemmar")) {
                        shell.destination = .members
                    }
                    .buttonStyle(.link).font(Typo.small).padding(Space.m)
                }
            }
            Register(title: tr("Modules", "Modules", "Moduler")) {
                ModuleLine(title: tr("LLM Gateway", "Passerelle LLM", "LLM-gateway"), status: shell.gateway.summary) { shell.destination = .gateway }
                Rule()
                ModuleLine(title: tr("AI Agents", "Agents IA", "AI-agenter"),
                           status: (tr("In development", "En développement", "Under utveckling"), .unavailable)) { shell.destination = .agents }
                Rule()
                ModuleLine(title: tr("Incidents", "Incidents", "Incidenter"),
                           status: (tr("Derived from blocks", "Issus des blocages", "Härledda från blockeringar"), .idle)) { shell.destination = .incidents }
            }
        }
    }
}

struct MemberLine: View {
    let member: WorkspaceMember
    let online: Bool

    var body: some View {
        HStack(spacing: 10) {
            PresenceMark(presence: online ? member.presence : .unknown)
            VStack(alignment: .leading, spacing: 1) {
                Text(member.name).font(Typo.small.weight(.medium)).lineLimit(1)
                Text(member.deviceName ?? (online ? member.presence.title : tr("Not verified", "Non vérifié", "Ej verifierat")))
                    .font(Typo.caption).foregroundStyle(Brand.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            if member.owner { Tag(text: tr("Owner", "Resp.", "Ägare")) }
            if member.you { Tag(text: tr("You", "Toi", "Du"), filled: true) }
        }
        .padding(.horizontal, Space.m).padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

struct ModuleLine: View {
    let title: String
    let status: (String, Custody)
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Text(title).font(Typo.small.weight(.medium))
                Spacer(minLength: 4)
                StateLabel(state: status.1, text: status.0)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(Brand.faint)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.m).frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverRow())
    }
}

extension GatewayMonitor {
    var summary: (String, Custody) {
        switch state {
        case .unchecked: (tr("Checking…", "Vérification…", "Kontrollerar…"), .idle)
        case .notRunning: (tr("Not running", "Non démarrée", "Körs inte"), .unavailable)
        case .healthy: (tr("Enforcing", "Active", "Aktiv"), .live)
        case .failing: (tr("Failing closed", "Fermée par sécurité", "Stängd av säkerhetsskäl"), .sealed)
        }
    }
}

// MARK: - Workspaces

struct WorkspacesScreen: View {
    @Bindable var shell: ShellModel
    @State private var inviteMessage: (String, Custody)?
    @State private var copying = false

    private var spaces: [Workspace] { shell.workspace.spaces.filter { matches(shell.search, $0.name, $0.root) } }

    var body: some View {
        Screen {
            PageHeader(
                title: tr("Workspaces", "Espaces de travail", "Arbetsytor"),
                subtitle: tr("Every workspace this Mac belongs to. Each one has its own host, policy and audit.",
                             "Chaque espace dont ce Mac fait partie. Chacun a son hôte, sa politique et son audit.",
                             "Varje arbetsyta Macen ingår i. Var och en har egen värd, policy och granskning."),
                scope: .device
            ) {
                Button(tr("Join…", "Rejoindre…", "Gå med…")) { shell.setup = .join }
                Button(tr("Create workspace", "Créer un espace", "Skapa arbetsyta"), systemImage: "plus") { shell.setup = .create }
                    .buttonStyle(.borderedProminent).tint(Brand.cobalt)
            }
            if let error = shell.workspace.error { Notice(text: error) }
            if let inviteMessage { Notice(text: inviteMessage.0, state: inviteMessage.1) }

            Register(title: tr("On this Mac", "Sur ce Mac", "På den här Macen"), count: spaces.count) {
                if spaces.isEmpty {
                    RegisterEmpty(
                        title: shell.search.isEmpty ? tr("No workspace yet", "Aucun espace pour l’instant", "Ingen arbetsyta än")
                                                    : tr("No workspace matches", "Aucun espace ne correspond", "Ingen arbetsyta matchar"),
                        detail: tr("Create a workspace to host your team’s files behind the policy gate, or join one with an invitation from its owner.",
                                   "Crée un espace pour héberger les fichiers de l’équipe derrière le contrôle, ou rejoins-en un avec une invitation de son responsable.",
                                   "Skapa en arbetsyta för teamets filer bakom policygrinden, eller gå med via en inbjudan från ägaren."),
                        symbol: "square.stack.3d.up.slash")
                }
                ForEach(Array(spaces.enumerated()), id: \.element.id) { index, space in
                    let open = shell.space?.id == space.id && !shell.workspace.demo
                    Button {
                        Task {
                            await shell.open(space)
                            shell.destination = .overview
                        }
                    } label: {
                        HStack(spacing: Space.m) {
                            Text(String(format: "WS-%02d", index + 1)).font(Typo.display(15)).foregroundStyle(Brand.faint)
                                .frame(width: 54, alignment: .leading)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(space.name).font(Typo.bodyStrong)
                                Text(space.root).font(.system(size: 11, design: .monospaced)).foregroundStyle(Brand.muted)
                                    .lineLimit(1).truncationMode(.head)
                            }
                            Spacer(minLength: Space.s)
                            if open { Tag(text: tr("Open", "Ouvert", "Öppen"), filled: true) }
                            StateLabel(state: space.online ? .live : .idle,
                                       text: space.online ? tr("Host online", "Hôte en ligne", "Värd online") : tr("Host offline", "Hôte hors ligne", "Värd offline"))
                                .frame(width: 120, alignment: .leading)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Brand.faint)
                        }
                        .padding(.horizontal, Space.m).padding(.vertical, 11)
                        .background(open ? Brand.cobalt.opacity(0.07) : .clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(HoverRow())
                    if space.id != spaces.last?.id { Rule() }
                }
            }

            if let space = shell.space, !shell.workspace.demo {
                Register(title: tr("Invite to \(space.name)", "Inviter dans \(space.name)", "Bjud in till \(space.name)")) {
                    HStack(spacing: Space.m) {
                        Text(tr("Invitations carry the host address and its certificate pin. Send them only to people who must access this workspace’s files.",
                                "L’invitation contient l’adresse de l’hôte et l’empreinte de son certificat. Envoie-la uniquement aux personnes qui doivent accéder aux fichiers.",
                                "Inbjudan innehåller värdens adress och certifikat. Skicka den bara till personer som behöver filerna."))
                            .font(Typo.small).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: Space.m)
                        Button(tr("Copy invitation", "Copier l’invitation", "Kopiera inbjudan"), systemImage: "link") { copyInvitation() }
                            .disabled(copying || shell.details?.online != true)
                            .ownerOnly(shell.isOwner)
                    }
                    .padding(Space.m)
                }
            }

            Button(tr("Explore the demonstration (sample data)", "Explorer la démonstration (données d’exemple)", "Utforska demonstrationen (exempeldata)"),
                   systemImage: "eye") {
                shell.openDemo()
                shell.destination = .overview
            }
            .buttonStyle(.link)
        }
    }

    private func copyInvitation() {
        guard let id = shell.space?.id else { return }
        copying = true
        Task {
            defer { copying = false }
            do {
                let link = try await shell.workspace.invitation()
                guard shell.space?.id == id else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(link, forType: .string)
                inviteMessage = (tr("Invitation copied to the clipboard.", "Invitation copiée dans le presse-papiers.", "Inbjudan kopierad."), .live)
            } catch {
                inviteMessage = (tr("The invitation is unavailable. Check the host connection and try again.",
                                    "L’invitation est indisponible. Vérifie la connexion à l’hôte et réessaie.",
                                    "Inbjudan är inte tillgänglig. Kontrollera värdanslutningen och försök igen."), .held)
            }
        }
    }
}

// MARK: - Members & Teams

struct MembersScreen: View {
    @Bindable var shell: ShellModel

    var body: some View {
        if let space = shell.space, let details = shell.details {
            let members = details.members.filter { matches(shell.search, $0.name, $0.deviceName) }
            Screen {
                PageHeader(
                    title: tr("Members & Teams", "Membres et équipes", "Medlemmar och team"),
                    subtitle: tr("Who can publish into \(space.name), from which device, and which teams the policy knows.",
                                 "Qui peut publier dans \(space.name), depuis quel appareil, et quelles équipes la politique connaît.",
                                 "Vem som kan publicera i \(space.name), från vilken enhet och vilka team policyn känner till."),
                    scope: .workspace(space.name)
                ) {
                    Button(tr("Edit teams in policy", "Modifier les équipes", "Redigera team i policyn")) { shell.destination = .policy }
                        .ownerOnly(shell.isOwner)
                }
                Notice(text: tr("Identity comes from the device key the host issued at join time. INVARIANT has no separate sign-in or SSO in this build.",
                                "L’identité vient de la clé d’appareil émise par l’hôte. Cette version n’a pas de connexion séparée ni de SSO.",
                                "Identiteten kommer från enhetsnyckeln som värden utfärdade. Den här versionen har ingen separat inloggning eller SSO."),
                       state: .info)
                if let error = shell.host?.actionError { Notice(text: error, state: .sealed) }

                Register(title: tr("Members", "Membres", "Medlemmar"), count: members.count) {
                    if members.isEmpty {
                        RegisterEmpty(title: tr("No member matches", "Aucun membre ne correspond", "Ingen medlem matchar"),
                                      detail: tr("Clear the search or invite someone from Workspaces.",
                                                 "Efface la recherche ou invite quelqu’un depuis Espaces de travail.",
                                                 "Rensa sökningen eller bjud in någon från Arbetsytor."))
                    }
                    ForEach(members) { member in
                        HStack(spacing: Space.m) {
                            MemberLine(member: member, online: details.online)
                            if let device = device(for: member) {
                                if device.suspended {
                                    Tag(text: tr("Paused", "En pause", "Pausad"), state: .sealed)
                                }
                                if !device.owner {
                                    Button(device.suspended ? tr("Restore", "Rétablir", "Återställ") : tr("Pause", "Suspendre", "Pausa")) {
                                        Task { await shell.host?.suspend(device.device, !device.suspended) }
                                    }
                                    .controlSize(.small)
                                    .disabled(!shell.canAct)
                                    .help(tr("Pausing a device holds every change it sends until restored.",
                                             "Suspendre un appareil retient ses modifications jusqu’à sa reprise.",
                                             "En pausad enhet får sina ändringar kvarhållna tills den återställs."))
                                    .padding(.trailing, Space.m)
                                }
                            }
                        }
                        if member.id != members.last?.id { Rule() }
                    }
                }

                Register(title: tr("Teams (from the active policy)", "Équipes (de la politique active)", "Team (från aktiv policy)"),
                         count: shell.policy?.definition.teams.count) {
                    if !shell.isOwner {
                        RegisterEmpty(title: tr("Visible to owners", "Visible des responsables", "Synligt för ägare"),
                                      detail: tr("Teams are part of the workspace policy, which only owners can read.",
                                                 "Les équipes font partie de la politique, lisible par les responsables.",
                                                 "Team ingår i policyn, som bara ägare kan läsa."), symbol: "lock")
                    } else if let teams = shell.policy?.definition.teams, !teams.isEmpty {
                        ForEach(teams) { team in
                            HStack(spacing: Space.m) {
                                Text(team.name).font(Typo.bodyStrong)
                                Spacer()
                                Text(team.members.compactMap { id in shell.policy?.members.first { $0.id == id }?.name ?? id }
                                    .joined(separator: ", "))
                                    .font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1)
                            }
                            .padding(.horizontal, Space.m).frame(minHeight: 38)
                            if team.id != teams.last?.id { Rule() }
                        }
                    } else {
                        RegisterEmpty(title: tr("No team defined", "Aucune équipe définie", "Inga team definierade"),
                                      detail: tr("Group members into teams in the Policy Builder to write one rule for many people.",
                                                 "Regroupe les membres en équipes dans la politique pour écrire une règle pour plusieurs personnes.",
                                                 "Gruppera medlemmar i team i policyverktyget för att skriva en regel för flera."))
                    }
                }
            }
        } else {
            NeedsWorkspace(shell: shell, destination: .members,
                           purpose: tr("Members, devices and teams of one workspace.", "Membres, appareils et équipes d’un espace.",
                                       "Medlemmar, enheter och team i en arbetsyta."))
        }
    }

    private func device(for member: WorkspaceMember) -> Overview.Member? {
        shell.overview?.members.first { $0.name == member.name }
    }
}

// MARK: - AI Agents

nonisolated struct GovernedAgents: Decodable {
    struct Agent: Decodable, Identifiable {
        struct Grant: Decodable, Identifiable {
            let id: String
            let expiresAt: Double
            let revokedAt: Double?
        }
        let id: String
        let name: String
        let status: String
        let ownerName: String?
        let grants: [Grant]
    }
    let agents: [Agent]
}

struct AgentsScreen: View {
    @Bindable var shell: ShellModel
    @State private var agents: GovernedAgents?
    @State private var problem: String?
    @State private var loading = false

    var body: some View {
        Screen {
            PageHeader(
                title: tr("AI Agents", "Agents IA", "AI-agenter"),
                subtitle: tr("Agent identities owned by members, their status and time-boxed grants.",
                             "Identités d’agents rattachées aux membres, leur statut et leurs autorisations limitées dans le temps.",
                             "Agentidentiteter som ägs av medlemmar, deras status och tidsbegränsade behörigheter."),
                scope: shell.space.map { .workspace($0.name) }
            )
            if shell.space == nil || shell.workspace.demo {
                ModuleStatus(kind: .needsWorkspace,
                             title: tr("Open a live workspace", "Ouvre un espace connecté", "Öppna en ansluten arbetsyta"),
                             detail: tr("Agents are registered on a workspace host. The demonstration has none.",
                                        "Les agents sont enregistrés sur l’hôte d’un espace. La démonstration n’en a pas.",
                                        "Agenter registreras på en arbetsytas värd. Demonstrationen har inga."))
            } else if !shell.isOwner {
                ModuleStatus(kind: .ownerOnly,
                             title: tr("Agent governance is an owner register", "La gouvernance des agents est réservée aux responsables", "Agentstyrning är ett ägarregister"),
                             detail: tr("Ask the workspace owner which agents act on your behalf.",
                                        "Demande au responsable quels agents agissent en ton nom.",
                                        "Fråga ägaren vilka agenter som agerar för din räkning."))
            } else if let agents {
                Register(title: tr("Registered agents", "Agents enregistrés", "Registrerade agenter"), count: agents.agents.count) {
                    if agents.agents.isEmpty {
                        RegisterEmpty(title: tr("No agent registered", "Aucun agent enregistré", "Ingen agent registrerad"),
                                      detail: tr("Agents get their own token and expiring grants from the host.",
                                                 "Les agents reçoivent leur propre jeton et des autorisations qui expirent.",
                                                 "Agenter får egen token och tidsbegränsade behörigheter."), symbol: "cpu")
                    }
                    ForEach(agents.agents) { agent in
                        let active = agent.grants.filter { $0.revokedAt == nil && $0.expiresAt > Date().timeIntervalSince1970 * 1000 }
                        HStack(spacing: Space.m) {
                            Text(agent.id).font(Typo.mono).foregroundStyle(Brand.faint)
                            Text(agent.name).font(Typo.bodyStrong)
                            Spacer()
                            Text(agent.ownerName ?? "—").font(Typo.small).foregroundStyle(Brand.muted)
                            Tag(text: tr("\(active.count) active grants", "\(active.count) autorisations", "\(active.count) behörigheter"))
                            StateLabel(state: agent.status == "active" ? .live : agent.status == "suspended" ? .held : .sealed, text: agent.status)
                        }
                        .padding(.horizontal, Space.m).frame(minHeight: 40)
                        if agent.id != agents.agents.last?.id { Rule() }
                    }
                }
            } else if loading {
                RegisterLoading(lines: 3)
            } else {
                ModuleStatus(
                    kind: .inDevelopment,
                    title: tr("Governed agents are not in this build", "Les agents gouvernés ne sont pas dans cette version", "Styrda agenter finns inte i den här versionen"),
                    detail: tr("The governance module (agent identities, grants, suspension and revocation) is being built on the core-security-governance branch. This app already speaks its contract and will list agents as soon as the workspace host serves it.",
                               "Le module de gouvernance (identités d’agents, autorisations, suspension et révocation) est en cours sur la branche core-security-governance. L’app parle déjà son contrat et listera les agents dès que l’hôte le servira.",
                               "Styrningsmodulen (agentidentiteter, behörigheter, avstängning och återkallelse) byggs på grenen core-security-governance. Appen talar redan dess kontrakt och listar agenter när värden erbjuder det."),
                    requirement: problem.map { tr("Bridge answer: \($0)", "Réponse du pont : \($0)", "Bryggans svar: \($0)") }
                )
            }
        }
        .task(id: shell.space?.id) { await load() }
    }

    private func load() async {
        guard let id = shell.space?.id, !shell.workspace.demo, shell.isOwner else { return }
        loading = true
        defer { loading = false }
        do {
            agents = try await shell.workspace.workspaceRequest("workspaceAgents", for: id)
            problem = nil
        } catch {
            agents = nil
            problem = describe(error)
        }
    }
}
