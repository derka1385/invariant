import AppKit
import SwiftUI

/// The main window: a persistent cabinet of sections on the left, the open register on the right.
struct InvariantShell: View {
    @Bindable var shell: ShellModel
    @Binding var showsQuickStart: Bool
    @AppStorage("invariant.quickStartSeen") private var quickStartSeen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var launching = true
    @State private var showsNotifications = false

    var body: some View {
        NavigationSplitView {
            Sidebar(shell: shell)
                .navigationSplitViewColumnWidth(min: 214, ideal: 236, max: 300)
        } detail: {
            VStack(spacing: 0) {
                if shell.stopped { StopBand(shell: shell).transition(.move(edge: .top).combined(with: .opacity)) }
                DetailView(shell: shell)
                    .id(shell.destination)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 6)))
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: shell.destination)
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: shell.stopped)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Brand.canvas)
            .navigationTitle(shell.destination.navParent.navTitle)
            .navigationSubtitle(subtitle)
        }
        .searchable(text: $shell.search, placement: .toolbar, prompt: searchPrompt)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if !shell.workspace.demo && !shell.workspace.inbox.isEmpty {
                    Menu {
                        ForEach(shell.workspace.inbox) { offer in
                            Section(tr("\(offer.from) invites you to \(offer.project)", "\(offer.from) t’invite dans \(offer.project)", "\(offer.from) bjuder in dig till \(offer.project)")) {
                                Button(tr("Join…", "Rejoindre…", "Gå med…")) {
                                    shell.joiningOffer = offer
                                    shell.setup = .join
                                }
                                Button(tr("Ignore", "Ignorer", "Ignorera")) {
                                    Task { await shell.workspace.dismissInvitation(offer) }
                                }
                            }
                        }
                    } label: {
                        Label(tr("Invitations (\(shell.workspace.inbox.count))", "Invitations (\(shell.workspace.inbox.count))", "Inbjudningar (\(shell.workspace.inbox.count))"),
                              systemImage: "envelope.badge")
                    }
                    .help(tr("Invitations from nearby Macs", "Invitations reçues des Mac à proximité", "Inbjudningar från Mac-datorer i närheten"))
                }
                if shell.space != nil && !shell.workspace.demo {
                    Button {
                        shell.showsNearby = true
                    } label: {
                        Label(tr("Invite nearby", "Inviter à proximité", "Bjud in i närheten"), systemImage: "person.badge.plus")
                    }
                    .help(tr("Invite a teammate on this network", "Inviter un coéquipier sur ce réseau", "Bjud in en kollega på det här nätverket"))
                }
                Button {
                    showsNotifications.toggle()
                } label: {
                    Label(tr("Notifications", "Notifications", "Aviseringar"),
                          systemImage: shell.pending.isEmpty ? "bell" : "bell.badge")
                }
                .help(tr("Changes awaiting signature and host alerts", "Modifications à signer et alertes de l’hôte",
                         "Ändringar som väntar på signatur och värdaviseringar"))
                .popover(isPresented: $showsNotifications, arrowEdge: .bottom) {
                    NotificationsPopover(shell: shell, close: { showsNotifications = false })
                }

            }
            if (shell.isOwner && !shell.workspace.demo) || shell.stopped {
                ToolbarItem(placement: .primaryAction) { EmergencyLever(shell: shell) }
            }
        }
        .foregroundStyle(Brand.ink)
        .tint(Brand.cobalt)
        .overlay(alignment: .bottomTrailing) { ToastView(shell: shell) }
        .overlay {
            if launching {
                LaunchSequence(ready: shell.loadedOnce) {
                    launching = false
                    if !quickStartSeen { showsQuickStart = true }
                }
                .transition(.opacity)
            }
        }
        .sheet(isPresented: $showsQuickStart, onDismiss: { quickStartSeen = true }) {
            QuickStartView {
                shell.openDemo()
                shell.destination = .overview
            }
        }
        .sheet(isPresented: $shell.showsNearby) {
            if let space = shell.space { NearbyInviteView(model: shell.workspace, space: space) }
        }
        .sheet(item: $shell.setup, onDismiss: { shell.joiningOffer = nil }) { mode in
            WorkspaceSetup(mode: mode, offer: shell.joiningOffer) { mode, name, parent, invitation, offer, agentDog in
                try await shell.workspace.connect(mode: mode, name: name, parent: parent, invitation: invitation, offer: offer, agentDog: agentDog)
                shell.destination = .overview
            }
        }
        .confirmationDialog(
            shell.stopped
                ? tr("Restore publication for everyone?", "Rétablir la publication pour tous ?", "Återuppta publicering för alla?")
                : tr("Stop publication for everyone?", "Arrêter la publication pour tous ?", "Stoppa publicering för alla?"),
            isPresented: $shell.confirmStop, titleVisibility: .visible
        ) {
            if shell.stopped {
                Button(tr("Restore publication", "Rétablir la publication", "Återuppta publicering")) {
                    Task { await shell.emergencyStop(false) }
                }
            } else {
                Button(tr("Stop all publication", "Arrêter toute publication", "Stoppa all publicering"), role: .destructive) {
                    Task { await shell.emergencyStop(true) }
                }
            }
            Button(tr("Cancel", "Annuler", "Avbryt"), role: .cancel) {}
        } message: {
            Text(shell.stopped
                 ? tr("Changes will go through the policy gate again. Approvals given before the stop must be resubmitted.",
                      "Les modifications repasseront par le contrôle. Les approbations données avant l’arrêt doivent être renvoyées.",
                      "Ändringar går genom policygrinden igen. Godkännanden från före stoppet måste skickas på nytt.")
                 : tr("Every member keeps their local files. No change reaches the team until an owner restores publication.",
                      "Chaque membre garde ses fichiers locaux. Aucune modification n’atteint l’équipe avant la reprise.",
                      "Varje medlem behåller sina lokala filer. Ingen ändring når teamet förrän en ägare återupptar."))
        }
        .task { await shell.run() }
    }

    private var subtitle: String {
        if shell.destination.workspaceScoped, let space = shell.space {
            return shell.workspace.demo ? "\(space.name) · " + tr("demonstration", "démonstration", "demonstration") : space.name
        }
        return tr("This Mac", "Ce Mac", "Den här Macen")
    }

    private var searchPrompt: String {
        switch shell.destination {
        case .audit, .incidents, .approvals: tr("Filter by path, member or rule", "Filtrer par chemin, membre ou règle", "Filtrera på sökväg, medlem eller regel")
        case .members: tr("Filter members", "Filtrer les membres", "Filtrera medlemmar")
        case .workspaces: tr("Filter workspaces", "Filtrer les espaces", "Filtrera arbetsytor")
        default: tr("Search this page", "Rechercher dans la page", "Sök på sidan")
        }
    }
}

// MARK: - Sidebar

private struct Sidebar: View {
    @Bindable var shell: ShellModel

    var body: some View {
        VStack(spacing: 0) {
            BrandWordmark()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.top, 40).padding(.bottom, 14)
            WorkspaceSwitcher(shell: shell)
                .padding(.horizontal, 10).padding(.bottom, 10)
            List(selection: Binding(get: { shell.destination.navParent }, set: { if let value = $0 { shell.destination = value } })) {
                ForEach(NavSection.allCases) { section in
                    Section(section.title) {
                        ForEach(section.items) { item in
                            row(item).tag(item)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            Rectangle().fill(Brand.rule).frame(height: 1)
            ProfileFooter(shell: shell)
        }
        .background(Brand.chrome)
    }

    @ViewBuilder
    private func row(_ item: Destination) -> some View {
        let label = Label {
            Text(item.navTitle)
        } icon: {
            Image(systemName: item.symbol).foregroundStyle(shell.destination.navParent == item ? Color.white : Brand.muted)
        }
        switch item {
        case .approvals where !shell.pending.isEmpty:
            label.badge(shell.pending.count)
        case .incidents:
            let blocked = (shell.host?.events ?? []).count { $0.decision == .block && !shell.seen.contains($0.id) }
            if blocked > 0 { label.badge(blocked) } else { label }
        default:
            label
        }
    }
}

private struct WorkspaceSwitcher: View {
    @Bindable var shell: ShellModel

    var body: some View {
        Menu {
            Section(tr("Organisation", "Organisation", "Organisation")) {
                Text(tr("No organisation configured", "Aucune organisation configurée", "Ingen organisation konfigurerad"))
            }
            Section(tr("Workspaces on this Mac", "Espaces sur ce Mac", "Arbetsytor på den här Macen")) {
                if shell.workspace.spaces.isEmpty {
                    Text(tr("None yet", "Aucun pour l’instant", "Inga ännu"))
                }
                ForEach(shell.workspace.spaces) { space in
                    Button {
                        Task { await shell.open(space) }
                    } label: {
                        if shell.space?.id == space.id && !shell.workspace.demo {
                            Label(space.name, systemImage: "checkmark")
                        } else {
                            Text(space.name)
                        }
                    }
                }
            }
            Divider()
            Button(tr("Join a workspace…", "Rejoindre un espace…", "Gå med i en arbetsyta…")) { shell.setup = .join }
            Button(tr("Create a workspace…", "Créer un espace…", "Skapa en arbetsyta…")) { shell.setup = .create }
            Divider()
            Button(tr("Open demonstration (sample data)", "Ouvrir la démonstration (données d’exemple)",
                      "Öppna demonstration (exempeldata)")) { shell.openDemo() }
            if shell.space != nil {
                Button(tr("Close workspace", "Fermer l’espace", "Stäng arbetsytan")) { shell.closeWorkspace() }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: shell.space == nil ? "square.dashed" : "square.stack.3d.up.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(shell.space == nil ? Brand.muted : Brand.cobalt)
                    .frame(width: 26, height: 26)
                    .background(Brand.raised, in: RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 1) {
                    Text(shell.space?.name ?? tr("Choose a workspace", "Choisir un espace", "Välj en arbetsyta"))
                        .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(caption).font(Typo.caption).foregroundStyle(Brand.muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Brand.muted)
            }
            .padding(6)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .background(Brand.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Brand.rule) }
        .accessibilityLabel(tr("Switch workspace", "Changer d’espace", "Byt arbetsyta"))
    }

    private var caption: String {
        guard let details = shell.details else {
            return shell.space == nil
                ? tr("No workspace open", "Aucun espace ouvert", "Ingen arbetsyta öppen")
                : tr("Connecting…", "Connexion…", "Ansluter…")
        }
        if shell.workspace.demo { return tr("Demonstration", "Démonstration", "Demonstration") }
        let role = details.manager ? tr("Owner", "Responsable", "Ägare") : tr("Member", "Membre", "Medlem")
        return role + " · " + (details.online ? tr("host online", "hôte en ligne", "värd online") : tr("host offline", "hôte hors ligne", "värd offline"))
    }
}

private struct BrandWordmark: View {
    var body: some View {
        if let logo = Brand.wordmark {
            // The PNG carries wide margins: crop to the letters (≈25% of its height).
            Image(nsImage: logo)
                .renderingMode(.template).resizable().scaledToFit()
                .frame(width: 132, height: 44).frame(height: 14).clipped()
                .foregroundStyle(Brand.ink)
                .accessibilityLabel("INVARIANT")
        } else {
            Text("INVARIANT").font(Typo.display(13, .medium)).tracking(5)
        }
    }
}

private struct ProfileFooter: View {
    @Bindable var shell: ShellModel

    var body: some View {
        Button {
            shell.destination = .account
        } label: {
            HStack(spacing: 10) {
                Group {
                    if shell.you == nil {
                        Image(systemName: "laptopcomputer").font(.system(size: 12, weight: .medium))
                    } else {
                        Text(initials).font(.system(size: 11, weight: .semibold))
                    }
                }
                .foregroundStyle(Brand.ink)
                .frame(width: 26, height: 26)
                .background(Brand.raised, in: Circle())
                .overlay { Circle().strokeBorder(Brand.ruleStrong) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(shell.you?.name ?? (Foundation.Host.current().localizedName ?? tr("This Mac", "Ce Mac", "Den här Macen")))
                        .font(Typo.small.weight(.medium)).lineLimit(1)
                    Text(role).font(Typo.caption).foregroundStyle(Brand.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "gearshape").foregroundStyle(Brand.muted).accessibilityHidden(true)
            }
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverRow())
        .accessibilityLabel(tr("My Account", "Mon compte", "Mitt konto"))
    }

    private var initials: String {
        let name = shell.you?.name ?? "?"
        return String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased()
    }

    private var role: String {
        guard let details = shell.details else { return tr("Local session", "Session locale", "Lokal session") }
        return details.manager ? tr("Workspace owner", "Responsable de l’espace", "Arbetsytans ägare")
            : tr("Workspace member", "Membre de l’espace", "Arbetsytans medlem")
    }
}

// MARK: - Emergency stop

private struct EmergencyLever: View {
    @Bindable var shell: ShellModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            shell.confirmStop = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: shell.stopped ? "lock.fill" : "octagon.fill")
                    .font(.system(size: 11, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                Text(shell.stopped ? tr("Stopped · Restore", "Arrêté · Rétablir", "Stoppad · Återuppta")
                                   : tr("Emergency stop", "Arrêt d’urgence", "Nödstopp"))
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(shell.stopped ? Color.white : Brand.alarm)
            .padding(.horizontal, 10).frame(height: 24)
            .background(shell.stopped ? Brand.alarm : Brand.alarm.opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Brand.alarm.opacity(shell.stopped ? 0 : 0.55)) }
            .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: shell.stopped)
        }
        .buttonStyle(.plain)
        .disabled(!shell.canAct)
        .opacity(shell.canAct ? 1 : 0.45)
        .help(help)
        .accessibilityLabel(shell.stopped ? tr("Restore publication", "Rétablir la publication", "Återuppta publicering")
                                          : tr("Emergency stop", "Arrêt d’urgence", "Nödstopp"))
    }

    private var help: String {
        if shell.space == nil || shell.workspace.demo {
            return tr("Open a live workspace to use the emergency stop.", "Ouvre un espace connecté pour utiliser l’arrêt d’urgence.",
                      "Öppna en ansluten arbetsyta för att använda nödstoppet.")
        }
        if !shell.isOwner {
            return tr("Only the workspace owner can stop publication.", "Seul le responsable peut arrêter la publication.",
                      "Endast ägaren kan stoppa publiceringen.")
        }
        if shell.host?.problem != nil {
            return tr("The host is not answering.", "L’hôte ne répond pas.", "Värden svarar inte.")
        }
        return tr("Stops every publication in this workspace until an owner restores it.",
                  "Arrête toute publication dans cet espace jusqu’à la reprise par un responsable.",
                  "Stoppar all publicering i arbetsytan tills en ägare återupptar den.")
    }
}

/// A sealed band across the content while publication is stopped.
private struct StopBand: View {
    @Bindable var shell: ShellModel

    var body: some View {
        HStack(spacing: Space.m) {
            Image(systemName: "lock.fill").foregroundStyle(Color.white).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("Publication is stopped", "La publication est arrêtée", "Publiceringen är stoppad"))
                    .font(Typo.bodyStrong).foregroundStyle(Color.white)
                Text(tr("Members keep working locally. Nothing reaches the team until an owner restores it.",
                        "Les membres continuent en local. Rien n’atteint l’équipe avant la reprise.",
                        "Medlemmar arbetar lokalt. Inget når teamet förrän en ägare återupptar."))
                    .font(Typo.small).foregroundStyle(Color.white.opacity(0.85))
            }
            Spacer()
            if shell.canAct {
                Button(tr("Restore…", "Rétablir…", "Återuppta…")) { shell.confirmStop = true }
                    .buttonStyle(.bordered).tint(.white)
            }
        }
        .padding(.horizontal, Space.xl).padding(.vertical, 10)
        .background(Brand.alarm.opacity(0.92))
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Notifications

private struct NotificationsPopover: View {
    @Bindable var shell: ShellModel
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("Notifications", "Notifications", "Aviseringar")).font(Typo.title)
                .padding(Space.m)
            Rule()
            if let problem = shell.host?.problem {
                item(.held, tr("Host not answering", "L’hôte ne répond pas", "Värden svarar inte"), problem, nil)
                Rule()
            }
            if shell.stopped {
                item(.sealed, tr("Publication is stopped", "La publication est arrêtée", "Publiceringen är stoppad"),
                     tr("Restore it from the toolbar.", "Rétablis-la depuis la barre d’outils.", "Återuppta från verktygsfältet."), nil)
                Rule()
            }
            if shell.pending.isEmpty && shell.host?.problem == nil && !shell.stopped {
                RegisterEmpty(
                    title: tr("Nothing needs you", "Rien ne t’attend", "Inget väntar på dig"),
                    detail: shell.space == nil
                        ? tr("Open a workspace to receive its approvals here.", "Ouvre un espace pour recevoir ses approbations ici.",
                             "Öppna en arbetsyta för att få dess godkännanden här.")
                        : tr("Held changes and host alerts appear here as they arrive.",
                             "Les modifications retenues et les alertes de l’hôte apparaissent ici.",
                             "Kvarhållna ändringar och värdaviseringar visas här."),
                    symbol: "bell.slash"
                )
            }
            ForEach(shell.pending.prefix(6)) { event in
                item(.held, event.path, "\(event.actor) · " + tr("awaiting signature", "à signer", "väntar på signatur"), .approvals)
                Rule()
            }
        }
        .frame(width: 340)
        .background(Brand.surface)
    }

    private func item(_ state: Custody, _ title: String, _ detail: String, _ target: Destination?) -> some View {
        Button {
            if let target { shell.destination = target }
            close()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: state.symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(state.tint)
                    .padding(.top, 4).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.small.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    Text(detail).font(Typo.caption).foregroundStyle(Brand.muted).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Space.m).padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverRow())
    }
}

private struct ToastView: View {
    @Bindable var shell: ShellModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let toast = shell.toast {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: toast.state.symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(toast.state.tint)
                        .padding(.top, 4).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(toast.title).font(Typo.bodyStrong)
                        Text(toast.detail).font(Typo.small).foregroundStyle(Brand.muted).lineLimit(2).truncationMode(.middle)
                        if let target = toast.destination {
                            Button(tr("Review", "Examiner", "Granska")) {
                                shell.destination = target
                                shell.toast = nil
                            }
                            .buttonStyle(.link).font(Typo.small.weight(.semibold)).padding(.top, 2)
                        }
                    }
                    Spacer(minLength: 0)
                    Button(tr("Dismiss", "Fermer", "Stäng"), systemImage: "xmark") { shell.toast = nil }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(Brand.muted)
                }
                .padding(Space.m)
                .frame(width: 340, alignment: .leading)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Brand.ruleStrong) }
                .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
                .padding(Space.l)
                .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                .id(toast.id)
                .task(id: toast.id) {
                    try? await Task.sleep(for: .seconds(7))
                    if shell.toast?.id == toast.id { shell.toast = nil }
                }
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isStaticText)
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.15), value: shell.toast)
    }
}

// MARK: - Launch

/// The mark draws and parts over the night ground while the bridge answers for the first time, then the cabinet opens.
private struct LaunchSequence: View {
    let ready: Bool
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var wordmark = false
    @State private var leaving = false
    @State private var minimumElapsed = false

    var body: some View {
        ZStack {
            // Follows the system appearance: a light app opens on paper, a dark one on night.
            Brand.canvas.ignoresSafeArea()
            VStack(spacing: 22) {
                AnimatedMark(lineWidth: 2.2).foregroundStyle(Brand.ink).frame(width: 72)
                    .shadow(color: Color(red: 0.24, green: 0.39, blue: 1).opacity(scheme == .dark ? 0.55 : 0.18), radius: 22, y: 0)
                BrandWordmark()
                    .opacity(wordmark ? 1 : 0)
                    .offset(y: wordmark || reduceMotion ? 0 : 6)
            }
            .scaleEffect(leaving && !reduceMotion ? 1.06 : 1)
        }
        .opacity(leaving ? 0 : 1)
        .allowsHitTesting(!leaving)
        .accessibilityHidden(true)
        .task {
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.6).delay(0.9)) { wordmark = true }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 250 : 1700))
            minimumElapsed = true
            finishIfReady()
            // Never hold the window behind the mark: the bridge can take long to start.
            try? await Task.sleep(for: .seconds(2.5))
            finish()
        }
        .onChange(of: ready) { _, _ in finishIfReady() }
    }

    private func finishIfReady() {
        if ready && minimumElapsed { finish() }
    }

    private func finish() {
        guard !leaving else { return }
        withAnimation(reduceMotion ? .linear(duration: 0.15) : .timingCurve(0.22, 1, 0.36, 1, duration: 0.55)) { leaving = true }
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            done()
        }
    }
}
