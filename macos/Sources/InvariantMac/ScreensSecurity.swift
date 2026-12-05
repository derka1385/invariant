import AppKit
import SwiftUI

// MARK: - Policy Builder

struct PolicyScreen: View {
    @Bindable var shell: ShellModel
    @State private var activated: PolicyOverview?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let space = shell.space, !shell.workspace.demo, shell.details != nil {
            if shell.isOwner {
                VStack(spacing: 0) {
                    if let activated {
                        HStack(spacing: Space.m) {
                            Tag(text: activated.status == .active
                                ? tr("Revision \(activated.revision) active", "Révision \(activated.revision) active", "Revision \(activated.revision) aktiv")
                                : tr("Policy revoked", "Politique révoquée", "Policy återkallad"),
                                state: activated.status == .active ? .live : .sealed, filled: false)
                            Text(activated.status == .active
                                 ? tr("New requests are checked against this revision. Held approvals must be re-evaluated.",
                                      "Les nouvelles demandes sont vérifiées avec cette révision. Les approbations en attente doivent être réévaluées.",
                                      "Nya förfrågningar kontrolleras mot denna revision. Väntande godkännanden måste omprövas.")
                                 : tr("Publication stays blocked until a new revision is activated.",
                                      "La publication reste bloquée jusqu’à l’activation d’une nouvelle révision.",
                                      "Publiceringen är blockerad tills en ny revision aktiveras."))
                                .font(Typo.small).foregroundStyle(Brand.muted)
                            Spacer()
                        }
                        .padding(.horizontal, Space.xl).padding(.vertical, 10)
                        .background(Brand.cobalt.opacity(0.10))
                        .overlay(alignment: .bottom) { Rule() }
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }
                    PolicyBuilderView(model: shell.workspace, space: space, embedded: true) { overview in
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.2)) { activated = overview }
                        shell.toast = ShellToast(
                            title: overview.status == .active
                                ? tr("Policy revision \(overview.revision) is active", "La révision \(overview.revision) est active", "Revision \(overview.revision) är aktiv")
                                : tr("Policy revoked", "Politique révoquée", "Policy återkallad"),
                            detail: tr("Digest recorded in the policy history.", "Empreinte inscrite dans l’historique.", "Kontrollsumman finns i historiken."),
                            state: overview.status == .active ? .live : .sealed)
                        Task { await shell.refreshPolicy() }
                    }
                    .id(space.id)
                }
            } else {
                Screen {
                    PageHeader(title: tr("Policy Builder", "Politique", "Policyverktyg"),
                               subtitle: tr("Rules that decide which changes publish, wait for approval or are refused.",
                                            "Les règles qui décident quelles modifications sont publiées, attendent une approbation ou sont refusées.",
                                            "Regler som avgör vilka ändringar som publiceras, väntar på godkännande eller nekas."),
                               scope: .workspace(space.name))
                    ModuleStatus(kind: .ownerOnly,
                                 title: tr("Only owners write policy", "Seuls les responsables écrivent la politique", "Endast ägare skriver policy"),
                                 detail: tr("Your changes are still checked by it. Rejected or held changes explain which rule applied in Approvals and Audit Logs.",
                                            "Tes modifications y sont soumises. Les approbations et le journal d’audit indiquent quelle règle s’est appliquée.",
                                            "Dina ändringar kontrolleras ändå. Godkännanden och granskningsloggen visar vilken regel som gällde."))
                }
            }
        } else if shell.workspace.demo {
            Screen {
                PageHeader(title: tr("Policy Builder", "Politique", "Policyverktyg"),
                           subtitle: tr("Rules that decide which changes publish, wait for approval or are refused.",
                                        "Les règles qui décident quelles modifications sont publiées, attendent une approbation ou sont refusées.",
                                        "Regler som avgör vilka ändringar som publiceras, väntar på godkännande eller nekas."))
                ModuleStatus(kind: .needsWorkspace,
                             title: tr("Policies live on a real host", "Les politiques vivent sur un vrai hôte", "Policyer finns på en riktig värd"),
                             detail: tr("The demonstration cannot preview or activate a policy. Open a workspace you own.",
                                        "La démonstration ne peut ni prévisualiser ni activer de politique. Ouvre un espace dont tu es responsable.",
                                        "Demonstrationen kan inte förhandsgranska eller aktivera policy. Öppna en arbetsyta du äger."))
            }
        } else {
            NeedsWorkspace(shell: shell, destination: .policy,
                           purpose: tr("Write, preview and activate the publication policy of a workspace.",
                                       "Écrire, prévisualiser et activer la politique de publication d’un espace.",
                                       "Skriv, förhandsgranska och aktivera en arbetsytas publiceringspolicy."))
        }
    }
}

// MARK: - Approvals

struct ApprovalsScreen: View {
    @Bindable var shell: ShellModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pending: [DecisionEvent] {
        shell.pending.filter { matches(shell.search, $0.path, $0.actor, $0.reason, $0.policyRule) }
    }

    private var answered: [DecisionEvent] {
        let signed = Set(shell.overview?.answers.map(\.event_id) ?? [])
        return (shell.host?.events ?? [])
            .filter { $0.pending == nil && signed.contains($0.id) }
            .filter { matches(shell.search, $0.path, $0.actor) }
    }

    var body: some View {
        if let space = shell.space, !shell.workspace.demo {
            Screen {
                PageHeader(
                    title: tr("Approvals", "Approbations", "Godkännanden"),
                    subtitle: tr("Changes the policy held for a human. Approving publishes exactly the reviewed content; rejecting keeps it local.",
                                 "Les modifications que la politique a retenues pour un humain. Approuver publie exactement le contenu examiné ; rejeter le laisse en local.",
                                 "Ändringar som policyn höll kvar för en människa. Godkänn publicerar exakt granskat innehåll; avvisa behåller det lokalt."),
                    scope: .workspace(space.name)
                ) {
                    if !shell.isOwner {
                        Tag(text: tr("Read only", "Lecture seule", "Endast läsning"), state: .idle)
                    }
                }
                if let problem = shell.host?.problem { Notice(text: problem) }
                if shell.stopped {
                    Notice(text: tr("Publication is stopped. Approvals given now take effect only after an owner restores it, and may need to be resubmitted.",
                                    "La publication est arrêtée. Les approbations ne prendront effet qu’après la reprise et devront peut-être être renvoyées.",
                                    "Publiceringen är stoppad. Godkännanden gäller först efter återupptagning och kan behöva skickas igen."),
                           state: .sealed)
                }

                Register(title: tr("Awaiting signature · ranked by expiry", "À signer · par expiration", "Väntar på signatur · efter utgång"),
                         count: shell.host == nil ? nil : pending.count) {
                    if shell.host?.overview == nil && shell.host?.problem == nil {
                        RegisterLoading(lines: 3)
                    } else if pending.isEmpty {
                        RegisterEmpty(
                            title: shell.search.isEmpty ? tr("Nothing to sign", "Rien à signer", "Inget att signera") : tr("No held change matches", "Aucune modification ne correspond", "Ingen ändring matchar"),
                            detail: tr("When a rule asks for approval, or the risk detector flags a change, it waits here with its diff.",
                                       "Quand une règle demande une approbation, ou que le détecteur signale un risque, la modification attend ici avec son diff.",
                                       "När en regel kräver godkännande eller detektorn flaggar en ändring väntar den här med sin diff."),
                            symbol: "checkmark.seal")
                    } else {
                        ForEach(pending) { event in
                            HeldChangeRow(event: event, shell: shell)
                                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                                                    removal: .opacity.animation(.easeOut(duration: 0.12))))
                            if event.id != pending.last?.id { Rule() }
                        }
                    }
                }
                .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.12), value: pending.map(\.id))

                Register(title: tr("Answered", "Répondues", "Besvarade"), count: answered.count) {
                    if answered.isEmpty {
                        RegisterEmpty(title: tr("No answer yet", "Aucune réponse", "Inga svar än"),
                                      detail: tr("Signed changes stay listed here with what the host did with them.",
                                                 "Les modifications signées restent listées ici avec la suite donnée par l’hôte.",
                                                 "Signerade ändringar listas här med vad värden gjorde."))
                    }
                    ForEach(answered.prefix(20)) { event in
                        HStack(spacing: Space.m) {
                            Image(systemName: Custody(event.decision).symbol).font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Custody(event.decision).tint).frame(width: 12)
                            Text(event.path).font(Typo.mono).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(event.actor).font(Typo.small).foregroundStyle(Brand.muted)
                            StateLabel(state: Custody(event.decision), text: event.status)
                            Text(event.date.clock).font(Typo.caption.monospacedDigit()).foregroundStyle(Brand.muted)
                        }
                        .padding(.horizontal, Space.m).frame(minHeight: 36)
                        Rule()
                    }
                }
            }
            .task(id: pending.map(\.id)) {
                try? await Task.sleep(for: .seconds(4))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) { shell.seen.formUnion(pending.map(\.id)) }
            }
        } else if shell.workspace.demo {
            DemoUnavailable(shell: shell, destination: .approvals)
        } else {
            NeedsWorkspace(shell: shell, destination: .approvals,
                           purpose: tr("Sign or reject changes the policy held for review.", "Signer ou rejeter les modifications retenues.",
                                       "Signera eller avvisa ändringar som hölls kvar."))
        }
    }
}

struct DemoUnavailable: View {
    @Bindable var shell: ShellModel
    let destination: Destination

    var body: some View {
        Screen {
            PageHeader(title: destination.title,
                       subtitle: tr("This register reads the live host journal.", "Ce registre lit le journal de l’hôte.", "Registret läser värdens journal."))
            ModuleStatus(kind: .needsWorkspace,
                         title: tr("Not available in the demonstration", "Indisponible dans la démonstration", "Inte tillgängligt i demonstrationen"),
                         detail: tr("The demonstration only carries a sample snapshot. Open a real workspace to see this register.",
                                    "La démonstration ne contient qu’un relevé d’exemple. Ouvre un vrai espace pour voir ce registre.",
                                    "Demonstrationen har bara en exempelbild. Öppna en riktig arbetsyta för att se registret."),
                         action: (tr("Open Workspaces", "Ouvrir les espaces", "Öppna arbetsytor"), { shell.destination = .workspaces }))
        }
    }
}

// MARK: - Incidents

struct IncidentsScreen: View {
    @Bindable var shell: ShellModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var blocked: [DecisionEvent] {
        (shell.host?.events ?? []).filter { $0.decision == .block }
            .filter { matches(shell.search, $0.path, $0.actor, $0.reason, $0.policyRule) }
    }

    var body: some View {
        if let space = shell.space, !shell.workspace.demo {
            Screen {
                PageHeader(
                    title: tr("Incidents", "Incidents", "Incidenter"),
                    subtitle: tr("Publications the gate refused, and stops in effect. Each line is a real host decision.",
                                 "Publications refusées par le contrôle et arrêts en vigueur. Chaque ligne est une décision réelle de l’hôte.",
                                 "Publiceringar som grinden nekade och stopp som gäller. Varje rad är ett verkligt värdbeslut."),
                    scope: .workspace(space.name)
                )
                Notice(text: tr("Incident workflow (assignment, severity, resolution notes) is in development. Until then this register is derived from blocked decisions only.",
                                "Le suivi d’incident (attribution, gravité, résolution) est en développement. D’ici là, ce registre ne reprend que les décisions bloquées.",
                                "Incidentflödet (tilldelning, allvarlighet, lösning) är under utveckling. Tills vidare härleds registret enbart från blockerade beslut."),
                       state: .info)
                if shell.stopped {
                    Register(title: tr("In effect", "En vigueur", "Gäller nu")) {
                        HStack(spacing: Space.m) {
                            StateLabel(state: .sealed, text: tr("Emergency stop: publication sealed for every member",
                                                                "Arrêt d’urgence : publication fermée pour tous",
                                                                "Nödstopp: publicering stängd för alla"))
                            Spacer()
                            Button(tr("Restore…", "Rétablir…", "Återuppta…")) { shell.confirmStop = true }
                                .disabled(!shell.canAct)
                        }
                        .padding(Space.m)
                    }
                }
                Register(title: tr("Refused publications", "Publications refusées", "Nekade publiceringar"), count: blocked.count) {
                    if shell.host?.overview == nil && shell.host?.problem == nil {
                        RegisterLoading(lines: 3)
                    } else if blocked.isEmpty {
                        RegisterEmpty(title: tr("No refused publication", "Aucune publication refusée", "Inga nekade publiceringar"),
                                      detail: tr("Out-of-scope writes, protected files and rejected reviews appear here.",
                                                 "Les écritures hors périmètre, les fichiers protégés et les revues rejetées apparaissent ici.",
                                                 "Skrivningar utanför behörighet, skyddade filer och avvisade granskningar visas här."),
                                      symbol: "checkmark.shield")
                    }
                    ForEach(blocked) { event in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: Space.m) {
                                Image(systemName: Custody.sealed.symbol).font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Custody.sealed.tint).frame(width: 12)
                                Text(event.path).font(Typo.mono).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Tag(text: event.policyRule)
                                Text(event.date.clock).font(Typo.caption.monospacedDigit()).foregroundStyle(Brand.muted)
                            }
                            Text("\(event.actor) · \(event.status) · \(event.reason)")
                                .font(Typo.small).foregroundStyle(Brand.muted).padding(.leading, 24).lineLimit(2)
                        }
                        .padding(.horizontal, Space.m).padding(.vertical, 9)
                        .background(shell.seen.contains(event.id) ? .clear : Brand.cobalt.opacity(0.09))
                        if event.id != blocked.last?.id { Rule() }
                    }
                }
            }
            .task(id: blocked.map(\.id)) {
                try? await Task.sleep(for: .seconds(4))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) { shell.seen.formUnion(blocked.map(\.id)) }
            }
        } else if shell.workspace.demo {
            DemoUnavailable(shell: shell, destination: .incidents)
        } else {
            NeedsWorkspace(shell: shell, destination: .incidents,
                           purpose: tr("Refused publications and stops in effect.", "Publications refusées et arrêts en vigueur.",
                                       "Nekade publiceringar och stopp som gäller."))
        }
    }
}

// MARK: - LLM Gateway

struct GatewayScreen: View {
    @Bindable var shell: ShellModel

    var body: some View {
        Screen {
            PageHeader(
                title: tr("LLM Gateway", "Passerelle LLM", "LLM-gateway"),
                subtitle: tr("A policy-governed proxy in front of model providers: identity, data-loss checks, Prolog policy and human approval before any prompt leaves.",
                             "Un proxy gouverné par la politique devant les fournisseurs de modèles : identité, contrôle des fuites, politique Prolog et approbation humaine avant tout envoi.",
                             "En policystyrd proxy framför modellleverantörer: identitet, dataläckagekontroll, Prolog-policy och mänskligt godkännande innan något skickas."),
                scope: .organisation
            ) {
                Button(tr("Check now", "Vérifier", "Kontrollera"), systemImage: "arrow.clockwise") { Task { await shell.gateway.refresh() } }
            }

            switch shell.gateway.state {
            case .unchecked:
                RegisterLoading(lines: 2)
            case let .notRunning(reason):
                ModuleStatus(
                    kind: .notConfigured,
                    title: tr("No gateway is answering", "Aucune passerelle ne répond", "Ingen gateway svarar"),
                    detail: tr("INVARIANT looked for the gateway at \(GatewayMonitor.address.absoluteString) and got no answer. The gateway is developed on the llm-security-gateway branch and runs as its own service.",
                               "INVARIANT a cherché la passerelle à \(GatewayMonitor.address.absoluteString) sans réponse. Elle est développée sur la branche llm-security-gateway et tourne comme un service séparé.",
                               "INVARIANT sökte gatewayen på \(GatewayMonitor.address.absoluteString) utan svar. Den utvecklas på grenen llm-security-gateway och körs som egen tjänst."),
                    requirement: tr("Start it with: python -m gateway.cli serve --config gateway/config.example.json (or set INVARIANT_GATEWAY_URL). Last error: \(reason)",
                                    "Démarre-la avec : python -m gateway.cli serve --config gateway/config.example.json (ou définis INVARIANT_GATEWAY_URL). Dernière erreur : \(reason)",
                                    "Starta den med: python -m gateway.cli serve --config gateway/config.example.json (eller sätt INVARIANT_GATEWAY_URL). Senaste fel: \(reason)")
                )
            case let .healthy(health):
                healthView(health, failing: false)
            case let .failing(health):
                Notice(text: tr("The gateway answers but reports a failure. It fails closed: no request is forwarded while its policy engine is down.",
                                "La passerelle répond mais signale une panne. Elle se ferme par sécurité : aucune requête n’est transmise tant que son moteur est arrêté.",
                                "Gatewayen svarar men rapporterar fel. Den stänger av säkerhetsskäl: inga förfrågningar skickas vidare."),
                       state: .sealed)
                if let health { healthView(health, failing: true) }
            }

            Register(title: tr("Contract", "Contrat", "Kontrakt")) {
                FactRow(label: tr("Address", "Adresse", "Adress"), value: GatewayMonitor.address.absoluteString, mono: true)
                Rule()
                FactRow(label: "OpenAI-compatible", value: "POST /v1/{provider}/chat/completions", mono: true)
                Rule()
                FactRow(label: "Anthropic-compatible", value: "POST /v1/{provider}/messages", mono: true)
                Rule()
                FactRow(label: tr("Reviewer queue", "File des relecteurs", "Granskningskö"), value: "GET /admin/approvals", mono: true)
                Rule()
                FactRow(label: tr("Health", "Santé", "Hälsa"), value: "GET /healthz", mono: true)
            }
            Text(tr("Only traffic sent through the gateway is covered. Reviewer approvals need a reviewer token and are answered from the gateway CLI until this app is given one.",
                    "Seul le trafic qui passe par la passerelle est couvert. Les approbations des relecteurs demandent un jeton relecteur et se font depuis la CLI tant que l’app n’en a pas.",
                    "Endast trafik genom gatewayen omfattas. Granskares godkännanden kräver en granskartoken och görs via CLI tills appen får en."))
                .font(Typo.small).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func healthView(_ health: GatewayMonitor.Health, failing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            FactStrip(cells: [
                .init(label: tr("State", "État", "Status"), value: failing ? tr("Failing closed", "Fermée par sécurité", "Stängd") : tr("Enforcing", "Active", "Aktiv"),
                      state: failing ? .sealed : .live),
                .init(label: tr("Policy version", "Version de politique", "Policyversion"), value: health.policy_version.map { String($0.prefix(12)) } ?? "—",
                      state: health.policy_version == nil ? .unavailable : .live),
                .init(label: tr("Providers", "Fournisseurs", "Leverantörer"), value: String(health.providers?.count ?? 0), state: .idle),
                .init(label: tr("Last check", "Dernière vérification", "Senaste kontroll"), value: shell.gateway.checked?.clock ?? "—", state: .idle)
            ])
            Register(title: tr("Providers", "Fournisseurs", "Leverantörer"), count: health.providers?.count) {
                let providers = (health.providers ?? [:]).sorted { $0.key < $1.key }
                if providers.isEmpty {
                    RegisterEmpty(title: tr("No provider configured", "Aucun fournisseur configuré", "Ingen leverantör konfigurerad"),
                                  detail: tr("Add providers to the gateway configuration and policy.", "Ajoute des fournisseurs dans la configuration et la politique de la passerelle.",
                                             "Lägg till leverantörer i gatewayens konfiguration och policy."))
                }
                ForEach(providers, id: \.key) { name, kind in
                    HStack {
                        Text(name).font(Typo.mono)
                        Spacer()
                        Tag(text: kind == "mock" ? tr("Mock provider", "Fournisseur simulé", "Simulerad") : tr("Real provider", "Fournisseur réel", "Riktig"),
                            state: kind == "mock" ? .info : .live)
                    }
                    .padding(.horizontal, Space.m).frame(minHeight: 36)
                    if name != providers.last?.key { Rule() }
                }
            }
        }
    }
}

// MARK: - Data Access

struct DataAccessScreen: View {
    @Bindable var shell: ShellModel

    var body: some View {
        if let space = shell.space {
            VStack(spacing: 0) {
                Screen {
                    PageHeader(
                        title: tr("Data Access", "Accès aux données", "Dataåtkomst"),
                        subtitle: tr("Shared files of \(space.name), which ones run code, which are protected, and who can reach the host.",
                                     "Fichiers partagés de \(space.name), ceux qui exécutent du code, ceux qui sont protégés, et qui peut joindre l’hôte.",
                                     "Delade filer i \(space.name), vilka som kör kod, vilka som är skyddade och vem som når värden."),
                        scope: .workspace(space.name)
                    )
                    AccessView(model: shell.workspace, space: space)
                }
            }
        } else {
            NeedsWorkspace(shell: shell, destination: .dataAccess,
                           purpose: tr("Shared files and access to one workspace.", "Fichiers partagés et accès d’un espace.",
                                       "Delade filer och åtkomst för en arbetsyta."))
        }
    }
}
