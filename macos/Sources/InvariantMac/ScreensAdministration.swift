import AppKit
import SwiftUI

// MARK: - Organisation Settings

struct SettingsScreen: View {
    @Bindable var shell: ShellModel

    var body: some View {
        Screen {
            PageHeader(
                title: tr("Organisation Settings", "Réglages", "Inställningar"),
                subtitle: tr("Organisation-wide settings first, then the controls of the open workspace.",
                             "Les réglages de l’organisation d’abord, puis ceux de l’espace ouvert.",
                             "Organisationens inställningar först, sedan den öppna arbetsytans kontroller.")
            )
            Text(tr("Organisation", "Organisation", "Organisation")).font(Typo.title)
            ModuleStatus(
                kind: .notConfigured,
                title: tr("No organisation management in this build", "Pas de gestion d’organisation dans cette version", "Ingen organisationshantering i den här versionen"),
                detail: tr("The organisation identifier is set by the deployment. Creating organisations, inviting administrators across workspaces and single sign-on are not implemented, so INVARIANT does not pretend to manage them.",
                           "L’identifiant d’organisation est fixé par le déploiement. Créer des organisations, inviter des administrateurs sur plusieurs espaces et l’authentification unique ne sont pas implémentés : INVARIANT ne prétend pas les gérer.",
                           "Organisationens id sätts av driftsättningen. Att skapa organisationer, bjuda in administratörer över arbetsytor och enkel inloggning är inte implementerat, så INVARIANT låtsas inte hantera det.")
            )

            if let space = shell.space, let details = shell.details {
                Text(tr("Workspace · \(space.name)", "Espace · \(space.name)", "Arbetsyta · \(space.name)")).font(Typo.title).padding(.top, 8)
                FactStrip(cells: shell.factCells)
                if shell.workspace.demo {
                    Notice(text: tr("Settings of the demonstration cannot be changed.", "Les réglages de la démonstration ne peuvent pas être modifiés.",
                                    "Demonstrationens inställningar kan inte ändras."), state: .info)
                } else if details.manager {
                    Register(title: tr("Gate and risk detector", "Contrôle et détecteur de risque", "Grind och riskdetektor")) {
                        DetectorSettingsView(model: shell.workspace, space: space, embedded: true)
                    }
                    .frame(maxWidth: 640, alignment: .leading)
                    Register(title: tr("Emergency stop", "Arrêt d’urgence", "Nödstopp")) {
                        HStack(spacing: Space.m) {
                            StateLabel(state: shell.stopped ? .sealed : .live,
                                       text: shell.stopped ? tr("Publication stopped", "Publication arrêtée", "Publicering stoppad")
                                                           : tr("Publication open", "Publication ouverte", "Publicering öppen"))
                            Spacer()
                            Button(shell.stopped ? tr("Restore…", "Rétablir…", "Återuppta…") : tr("Stop all publication…", "Tout arrêter…", "Stoppa all publicering…")) {
                                shell.confirmStop = true
                            }
                            .disabled(!shell.canAct)
                        }
                        .padding(Space.m)
                    }
                    .frame(maxWidth: 640, alignment: .leading)
                } else {
                    ModuleStatus(kind: .ownerOnly,
                                 title: tr("Workspace settings belong to its owner", "Les réglages appartiennent au responsable", "Inställningarna tillhör ägaren"),
                                 detail: tr("You can see the state above. Ask the owner to change the detector or stop publication.",
                                            "Tu vois l’état ci-dessus. Demande au responsable de changer le détecteur ou d’arrêter la publication.",
                                            "Du ser statusen ovan. Be ägaren ändra detektorn eller stoppa publiceringen."))
                }
            }
        }
    }
}

// MARK: - Integrations

struct IntegrationsScreen: View {
    @Bindable var shell: ShellModel

    var body: some View {
        Screen {
            PageHeader(
                title: tr("Integrations", "Intégrations", "Integrationer"),
                subtitle: tr("Services INVARIANT talks to, as they answer right now.", "Les services avec lesquels INVARIANT échange, tels qu’ils répondent maintenant.",
                             "Tjänster INVARIANT talar med, som de svarar just nu."),
                scope: .organisation
            )
            Register(title: tr("Security services", "Services de sécurité", "Säkerhetstjänster")) {
                line(tr("SyncHack host and publication gate", "Hôte SyncHack et contrôle de publication", "SyncHack-värd och publiceringsgrind"),
                     tr("Every change passes here before reaching the team.", "Chaque modification passe ici avant d’atteindre l’équipe.", "Varje ändring passerar här innan den når teamet."),
                     gate)
                Rule()
                line(tr("Policy decision service (Prolog)", "Service de décision (Prolog)", "Policybeslutstjänst (Prolog)"),
                     tr("Prolog engine behind POST /v1/decisions.", "Moteur Prolog derrière POST /v1/decisions.", "Prolog-motor bakom POST /v1/decisions."),
                     decisionService)
                Rule()
                line(tr("AgentDoG risk detector", "Détecteur de risque AgentDoG", "AgentDoG riskdetektor"),
                     tr("Can only escalate a change to review, never publish one.", "Peut seulement mettre une modification en revue, jamais la publier.",
                        "Kan bara skicka en ändring till granskning, aldrig publicera."),
                     detector)
                Rule()
                line(tr("LLM Security Gateway", "Passerelle de sécurité LLM", "LLM-säkerhetsgateway"), GatewayMonitor.address.absoluteString, shell.gateway.summary) {
                    shell.destination = .gateway
                }
                Rule()
                line(tr("Governance API (agents)", "API de gouvernance (agents)", "Styrnings-API (agenter)"),
                     tr("Agent identities and grants.", "Identités et autorisations d’agents.", "Agentidentiteter och behörigheter."),
                     (tr("In development", "En développement", "Under utveckling"), .unavailable)) { shell.destination = .agents }
                Rule()
                line(tr("Configured host journal", "Journal d’un hôte configuré", "Konfigurerad värdjournal"), Connection.file.path,
                     Connection.load() == nil ? (tr("No connection file", "Aucun fichier de connexion", "Ingen anslutningsfil"), .unavailable)
                                              : (tr("Connection file present", "Fichier de connexion présent", "Anslutningsfil finns"), .live))
            }
            Register(title: tr("Not available in this build", "Non disponibles dans cette version", "Inte tillgängligt i versionen")) {
                let missing = [(tr("Single sign-on (SAML / OIDC)", "Authentification unique (SAML / OIDC)", "Enkel inloggning (SAML / OIDC)"), "key"),
                               (tr("SIEM export", "Export SIEM", "SIEM-export"), "tray.and.arrow.up"),
                               (tr("Slack / Teams alerts", "Alertes Slack / Teams", "Slack-/Teams-aviseringar"), "bubble.left.and.bubble.right"),
                               (tr("Ticketing", "Gestion de tickets", "Ärendehantering"), "ticket")]
                ForEach(Array(missing.enumerated()), id: \.offset) { index, item in
                    HStack(spacing: Space.m) {
                        Image(systemName: item.1).foregroundStyle(Brand.faint).frame(width: 18).accessibilityHidden(true)
                        Text(item.0).font(Typo.small.weight(.medium))
                        Spacer()
                        Tag(text: tr("Not configured", "Non configuré", "Ej konfigurerad"), state: .unavailable)
                    }
                    .padding(.horizontal, Space.m).frame(minHeight: 36)
                    if index < missing.count - 1 { Rule() }
                }
            }
        }
    }

    private var gate: (String, Custody) {
        guard let details = shell.details else { return (tr("No workspace open", "Aucun espace ouvert", "Ingen arbetsyta öppen"), .idle) }
        if shell.workspace.demo { return (tr("Demonstration", "Démonstration", "Demonstration"), .info) }
        return details.online ? (tr("Connected", "Connecté", "Ansluten"), .live) : (tr("Host offline", "Hôte hors ligne", "Värd offline"), .unavailable)
    }

    private var decisionService: (String, Custody) {
        guard let details = shell.details else { return (tr("No workspace open", "Aucun espace ouvert", "Ingen arbetsyta öppen"), .idle) }
        if details.mock { return (tr("Simulated (MOCK)", "Simulé (MOCK)", "Simulerad (MOCK)"), .info) }
        switch details.gate {
        case "ready": return (details.gateTitle, .live)
        case "unauthorized": return (details.gateTitle, .sealed)
        case "stopped": return (details.gateTitle, .sealed)
        default: return (details.gateTitle, .held)
        }
    }

    private var detector: (String, Custody) {
        guard let details = shell.details else { return (tr("No workspace open", "Aucun espace ouvert", "Ingen arbetsyta öppen"), .idle) }
        let live = ["local", "external"].contains(details.detectorLocation ?? "")
        return (details.detectorTitle, details.mock ? .info : live ? .live : .unavailable)
    }

    private func line(_ title: String, _ detail: String, _ status: (String, Custody), open: (() -> Void)? = nil) -> some View {
        HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.bodyStrong)
                Text(detail).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            }
            Spacer(minLength: Space.m)
            StateLabel(state: status.1, text: status.0)
            if let open {
                Button(tr("Open", "Ouvrir", "Öppna"), action: open).buttonStyle(.link).font(Typo.small)
            }
        }
        .padding(.horizontal, Space.m).padding(.vertical, 10)
    }
}

// MARK: - My Account

struct AccountScreen: View {
    @Bindable var shell: ShellModel
    @AppStorage(AppLanguage.storageKey) private var language = AppLanguage.system.rawValue
    @AppStorage("invariant.appearance") private var appearance = "dark"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Screen {
            PageHeader(
                title: tr("My Account", "Mon compte", "Mitt konto"),
                subtitle: tr("Who this Mac is to the open workspace, and how INVARIANT looks and speaks.",
                             "Qui est ce Mac pour l’espace ouvert, et comment INVARIANT s’affiche et parle.",
                             "Vem den här Macen är för den öppna arbetsytan och hur INVARIANT ser ut och talar."),
                scope: .device
            )
            Register(title: tr("Identity", "Identité", "Identitet")) {
                if let you = shell.you, let space = shell.space {
                    FactRow(label: tr("Name in workspace", "Nom dans l’espace", "Namn i arbetsytan"), value: you.name)
                    Rule()
                    FactRow(label: tr("Workspace", "Espace", "Arbetsyta"), value: space.name)
                    Rule()
                    FactRow(label: tr("Role", "Rôle", "Roll"),
                            value: you.owner ? tr("Owner: signs changes, writes policy, stops publication", "Responsable : signe, écrit la politique, arrête la publication", "Ägare: signerar, skriver policy, stoppar publicering")
                                             : tr("Member: publishes through the gate, reads own decisions", "Membre : publie via le contrôle, lit ses décisions", "Medlem: publicerar via grinden, läser sina beslut"),
                            state: you.owner ? .live : .idle)
                    Rule()
                    FactRow(label: tr("Device", "Appareil", "Enhet"), value: you.deviceName ?? Host.currentName)
                } else {
                    RegisterEmpty(title: tr("No account system", "Aucun système de compte", "Inget kontosystem"),
                                  detail: tr("INVARIANT has no sign-in. Your identity is the device key a workspace host issues when you create or join it.",
                                             "INVARIANT n’a pas de connexion. Ton identité est la clé d’appareil émise par l’hôte quand tu crées ou rejoins un espace.",
                                             "INVARIANT har ingen inloggning. Din identitet är enhetsnyckeln värden utfärdar när du skapar eller går med i en arbetsyta."),
                                  symbol: "person.crop.circle.badge.questionmark")
                }
            }
            .frame(maxWidth: 720, alignment: .leading)

            Register(title: tr("Preferences", "Préférences", "Inställningar")) {
                HStack {
                    Text(tr("Language", "Langue", "Språk")).font(Typo.small).foregroundStyle(Brand.muted).frame(width: 150, alignment: .leading)
                    Picker(tr("Language", "Langue", "Språk"), selection: $language) {
                        ForEach(AppLanguage.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .labelsHidden().frame(width: 200)
                    Spacer()
                }
                .padding(.horizontal, Space.m).frame(minHeight: 40)
                Rule()
                HStack {
                    Text(tr("Appearance", "Apparence", "Utseende")).font(Typo.small).foregroundStyle(Brand.muted).frame(width: 150, alignment: .leading)
                    Picker(tr("Appearance", "Apparence", "Utseende"), selection: $appearance) {
                        Text(tr("Dark", "Sombre", "Mörkt")).tag("dark")
                        Text(tr("Light", "Clair", "Ljust")).tag("light")
                        Text(tr("Follow macOS", "Suivre macOS", "Följ macOS")).tag("system")
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 300)
                    Spacer()
                }
                .padding(.horizontal, Space.m).frame(minHeight: 40)
                Rule()
                FactRow(label: tr("Motion", "Animations", "Rörelse"),
                        value: reduceMotion ? tr("Reduced (macOS setting)", "Réduites (réglage macOS)", "Reducerad (macOS-inställning)")
                                            : tr("Full · follows Reduce Motion in Accessibility", "Complètes · suit Réduire les animations", "Full · följer Minska rörelse"))
                Rule()
                HStack {
                    Text(tr("Opening film", "Film d’ouverture", "Öppningsfilm")).font(Typo.small).foregroundStyle(Brand.muted).frame(width: 150, alignment: .leading)
                    Button(tr("Play", "Lire", "Spela")) { openWindow(id: "opening-film") }
                    Spacer()
                }
                .padding(.horizontal, Space.m).frame(minHeight: 40)
            }
            .frame(maxWidth: 720, alignment: .leading)
        }
    }
}

extension Host {
    static var currentName: String { ProcessInfo.processInfo.hostName }
}
