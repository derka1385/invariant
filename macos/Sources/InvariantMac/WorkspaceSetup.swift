import AppKit
import SwiftUI

struct WorkspaceSetup: View {
    let offer: NearbyInvitation?
    let submit: (WorkspaceMode, String, URL, String, String?, Bool) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var entryFocused: Bool
    @State private var mode: WorkspaceMode
    @State private var names: [WorkspaceMode: String] = [:]
    @State private var parent: URL?
    @State private var invitation = ""
    @State private var error: String?
    @State private var busy = false

    @State private var agentDog = true

    init(mode: WorkspaceMode, offer: NearbyInvitation? = nil,
         submit: @escaping (WorkspaceMode, String, URL, String, String?, Bool) async throws -> Void) {
        _names = State(initialValue: offer.map { [.join: $0.project] } ?? [:])
        self.offer = offer
        _mode = State(initialValue: mode)
        self.submit = submit
    }

    private var joining: Bool { mode == .join }
    private var name: String { names[mode, default: ""].trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanInvitation: String { invitation.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var nameValid: Bool {
        !name.isEmpty && name.utf16.count <= 64 && !name.hasPrefix(".")
            && name.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\:").union(.controlCharacters)) == nil
    }
    private var canSubmit: Bool {
        !busy && nameValid && parent != nil && (!joining || !cleanInvitation.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 9) {
                Text(joining ? tr("Join a workspace", "Rejoindre un espace", "Gå med i en arbetsyta") : tr("Create a secure workspace", "Créer un espace sécurisé", "Skapa en säker arbetsyta"))
                    .font(.system(size: 26, weight: .medium)).tracking(-0.55)
                    .accessibilityAddTraits(.isHeader)
                Text(joining
                     ? offer.map { tr("Enter the code shown on \($0.from)’s screen to join their workspace.", "Saisis le code affiché sur l’écran de \($0.from) pour rejoindre son espace.", "Ange koden som visas på \($0.from)s skärm för att gå med i arbetsytan.") } ?? tr("Paste the invitation from your team. INVARIANT checks the host and prepares your folder.", "Colle l’invitation reçue de ton équipe. INVARIANT vérifie l’hôte et prépare ton dossier.", "Klistra in inbjudan från teamet. INVARIANT kontrollerar värden och förbereder mappen.")
                     : tr("Choose a name and location. INVARIANT creates the folder and starts the SyncHack host on this Mac.", "Choisis le nom et l’emplacement. INVARIANT crée le dossier et lance l’hôte SyncHack sur ce Mac.", "Välj namn och plats. INVARIANT skapar mappen och startar SyncHack-värden på den här Macen."))
                    .foregroundStyle(Brand.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Picker(tr("Access type", "Type d’accès", "Åtkomsttyp"), selection: $mode) {
                Text(tr("Join", "Rejoindre", "Gå med")).tag(WorkspaceMode.join)
                Text(tr("Create", "Créer", "Skapa")).tag(WorkspaceMode.create)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .disabled(busy || offer != nil)
            .onChange(of: mode) { _, _ in
                error = nil
                entryFocused = true
            }

            VStack(alignment: .leading, spacing: 15) {
                if joining {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("Team invitation", "Invitation d’équipe", "Teaminbjudan")).font(.callout.weight(.medium))
                        SecureField(offer == nil ? tr("Paste the full link", "Colle le lien complet", "Klistra in hela länken") : tr("Host code", "Code de l’hôte", "Värdens kod"), text: $invitation)
                            .accessibilityLabel(tr("Team invitation", "Invitation d’équipe", "Teaminbjudan"))
                            .focused($entryFocused)
                        Text(tr("Ask the owner who created the workspace for an invitation.", "Demande une invitation au responsable qui a créé l’espace.", "Be ägaren som skapade arbetsytan om en inbjudan."))
                            .font(.caption).foregroundStyle(Brand.muted)
                    }
                } else {
                    Toggle(tr("Analyze changes with AgentDoG", "Analyser les modifications avec AgentDoG", "Analysera ändringar med AgentDoG"), isOn: $agentDog)
                    Text(tr("The model runs on this Mac. The workspace owner approves each publication.", "Le modèle tourne sur ce Mac. Le responsable de l’espace approuve chaque publication.", "Modellen körs på den här Macen. Arbetsytans ägare godkänner varje publicering."))
                        .font(.caption).foregroundStyle(Brand.muted)
                }
                VStack(alignment: .leading, spacing: 6) {
                    let label = joining ? tr("Folder name on this Mac", "Nom du dossier sur ce Mac", "Mappnamn på den här Macen") : tr("Workspace name", "Nom de l’espace", "Arbetsytans namn")
                    Text(label).font(.callout.weight(.medium))
                    let field = TextField(tr("e.g. Design Ops", "Ex. Design Ops", "t.ex. Design Ops"), text: Binding(
                        get: { names[mode, default: ""] },
                        set: { names[mode] = $0 }
                    ))
                    .accessibilityLabel(label)
                    if joining { field } else { field.focused($entryFocused) }
                    if !name.isEmpty && !nameValid {
                        Text(tr("Up to 64 characters. Avoid slashes, colons and a leading dot.", "Utilise jusqu’à 64 caractères. Évite les barres obliques, les deux-points et le point initial.", "Högst 64 tecken. Undvik snedstreck, kolon och inledande punkt."))
                            .font(.caption).foregroundStyle(Brand.status(.block).foreground)
                    }
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(tr("Folder location", "Emplacement du dossier", "Mappens plats")).font(.callout.weight(.medium))
                        Text(destinationLabel)
                            .font(.caption).foregroundStyle(Brand.muted)
                            .lineLimit(2).truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                    Spacer()
                    Button(parent == nil ? "Choisir…" : "Modifier…", action: selectParent)
                }
                .padding(12)
                .background(Brand.canvas, in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Brand.rule) }
            }
            .textFieldStyle(.roundedBorder)
            .controlSize(.large)
            .disabled(busy)

            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(Brand.status(.block).foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            HStack(spacing: 12) {
                if busy {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                    Text(joining ? tr("Checking the host…", "Vérification de l’hôte…", "Kontrollerar värden…") : tr("Preparing the workspace…", "Préparation de l’espace…", "Förbereder arbetsytan…"))
                        .font(.callout).foregroundStyle(Brand.muted)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                Spacer()
                Button(tr("Cancel", "Annuler", "Avbryt")) { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
                Button(joining ? tr("Join workspace", "Rejoindre l’espace", "Gå med i arbetsytan") : tr("Create workspace", "Créer l’espace", "Skapa arbetsytan"), action: connect)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSubmit)
            }
        }
        .padding(26)
        .frame(width: 520)
        .background(Brand.surface)
        .foregroundStyle(Brand.ink)
        .onAppear { entryFocused = true }
        .interactiveDismissDisabled(busy)
    }

    private var destinationLabel: String {
        guard let parent else { return tr("Choose a local folder or a mounted volume.", "Choisis un dossier local ou un volume déjà monté.", "Välj en lokal mapp eller en monterad volym.") }
        return nameValid ? parent.appending(path: name).path(percentEncoded: false) : parent.path(percentEncoded: false)
    }

    private func selectParent() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = parent ?? FileManager.default.homeDirectoryForCurrentUser
        panel.prompt = tr("Choose", "Choisir", "Välj")
        panel.begin { response in
            if response == .OK { parent = panel.url }
        }
    }

    private func connect() {
        guard canSubmit, let parent else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await submit(mode, name, parent, cleanInvitation, offer?.id, !joining && agentDog)
                dismiss()
            } catch {
                self.error = recovery(for: error)
            }
        }
    }

    private func recovery(for failure: Error) -> String {
        let message = failure.localizedDescription
        let verbatim = ["Le moteur", "The SyncHack engine", "SyncHack-motorn", "Node.js",
                        "L’espace a été créé", "The workspace was created", "Arbetsytan skapades"]
        if verbatim.contains(where: message.hasPrefix) {
            return message
        }
        let source = message.lowercased()
        if source.contains("already exists") {
            return tr("A folder with this name already exists. Change the name or choose another location.", "Un dossier porte déjà ce nom. Change le nom ou choisis un autre emplacement.", "En mapp med det namnet finns redan. Byt namn eller välj en annan plats.")
        }
        if source.contains("already synced") || source.contains("can't share") {
            return tr("Choose a location outside workspaces already synchronised.", "Choisis un emplacement en dehors des espaces déjà synchronisés.", "Välj en plats utanför redan synkroniserade arbetsytor.")
        }
        if source.contains("enoent") || source.contains("eacces") || source.contains("eperm") {
            return tr("The location is unavailable or protected. Choose a folder you can write to.", "L’emplacement est indisponible ou protégé. Choisis un dossier où tu peux écrire.", "Platsen är otillgänglig eller skyddad. Välj en mapp du kan skriva i.")
        }
        if source.contains("openssl") { return tr("The host certificate could not be created. Check that OpenSSL is available on this Mac.", "Le certificat de l’hôte n’a pas pu être créé. Vérifie la disponibilité d’OpenSSL sur ce Mac.", "Värdcertifikatet kunde inte skapas. Kontrollera att OpenSSL finns på Macen.") }
        if joining {
            if source.contains("expired") || source.contains("invite looks like") || source.contains("https invitation") {
                return tr("The invitation is incomplete or expired. Ask the team to copy it again.", "L’invitation est incomplète ou expirée. Demande à l’équipe de la copier à nouveau.", "Inbjudan är ofullständig eller har gått ut. Be teamet kopiera den igen.")
            }
            if source.contains("does not advertise") {
                return tr("This host has no INVARIANT gate. Ask for an invitation to a compatible workspace.", "Cet hôte ne dispose pas du contrôle INVARIANT. Demande une invitation à un espace compatible.", "Värden saknar INVARIANT-grind. Be om en inbjudan till en kompatibel arbetsyta.")
            }
            if source.contains("key does not match") || source.contains("certificate") {
                return tr("The host’s identity could not be verified. Ask the owner for a fresh invitation.", "L’identité de l’hôte n’a pas pu être vérifiée. Demande une invitation récente au responsable.", "Värdens identitet kunde inte verifieras. Be ägaren om en ny inbjudan.")
            }
            return tr("Could not join the workspace. Check the network and ask the owner whether the app is open on the host Mac.", "Impossible de rejoindre l’espace. Vérifie le réseau et demande au responsable si l’app est ouverte sur le Mac hôte.", "Kunde inte gå med. Kontrollera nätverket och fråga ägaren om appen är öppen på värd-Macen.")
        }
        return tr("The workspace could not start. Check that the folder is accessible and try again.", "L’espace n’a pas pu démarrer. Vérifie que le dossier est accessible et réessaie.", "Arbetsytan kunde inte starta. Kontrollera att mappen är åtkomlig och försök igen.")
    }
}
