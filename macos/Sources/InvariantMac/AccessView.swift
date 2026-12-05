import AppKit
import Darwin
import SwiftUI
import UniformTypeIdentifiers

struct AccessView: View {
    let model: WorkspaceModel
    let space: Workspace

    @State private var showsServerConnection = false
    @State private var finderError: String?
    @State private var locatingFile = false
    @State private var refreshing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            sharedFiles
            if !model.demo { networkStorage }
        }
        .foregroundStyle(Brand.ink)
        .sheet(isPresented: $showsServerConnection) { ServerConnectionSheet() }
        .onChange(of: space.id) {
            finderError = nil
            showsServerConnection = false
        }
    }

    private var sharedFiles: some View {
        VStack(alignment: .leading, spacing: 0) {
            fileHeader.padding(18)
            Divider()
            if model.files.isEmpty {
                emptyFolder.padding(18)
            } else {
                ForEach(model.files) { file in
                    if model.demo {
                        fileRow(file)
                    } else {
                        Button {
                            if file.dir { browse(file.path) }
                            else { openInFinder(file.path) }
                        } label: {
                            fileRow(file)
                        }
                        .buttonStyle(HoverRow())
                        .accessibilityHint(file.dir ? tr("Opens this folder", "Ouvre ce dossier", "Öppnar mappen") : tr("Shows this file in Finder", "Affiche ce fichier dans le Finder", "Visar filen i Finder"))
                    }
                    if file.id != model.files.last?.id { Divider().padding(.leading, 50) }
                }
            }
            if !model.demo {
                Divider()
                fileLocation.padding(18)
            }
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Brand.rule).allowsHitTesting(false) }
    }

    private var fileHeader: some View {
        VStack(alignment: .leading, spacing: 13) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    fileTitle.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    fileActions.fixedSize()
                }
                VStack(alignment: .leading, spacing: 12) {
                    fileTitle
                    fileActions
                }
            }
            if !model.folder.isEmpty {
                HStack(spacing: 8) {
                    Button(tr("Parent folder", "Dossier parent", "Överordnad mapp"), systemImage: "arrow.up") {
                        browse(model.folder.split(separator: "/").dropLast().joined(separator: "/"))
                    }
                    .buttonStyle(.borderless)
                    Text(model.folder)
                        .foregroundStyle(Brand.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .accessibilityLabel(tr("Current folder, \(model.folder)", "Dossier actuel, \(model.folder)", "Aktuell mapp, \(model.folder)"))
                }
                .font(.callout)
            }
        }
    }

    private var fileTitle: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(model.demo ? tr("Demonstration files", "Fichiers de démonstration", "Demonstrationsfiler") : tr("Workspace files", "Fichiers de l’espace", "Arbetsytans filer"))
                .font(.title2.weight(.medium))
                .accessibilityAddTraits(.isHeader)
            if !model.demo {
                Text(model.details?.online ?? space.online
                     ? tr("Browse the files available here.", "Parcours les fichiers disponibles ici.", "Bläddra bland filerna här.")
                     : tr("Host offline. You can still browse the files already here.", "Hôte hors ligne. Tu peux consulter les fichiers encore disponibles.", "Värden är offline. Du kan fortfarande bläddra bland filerna som finns här."))
                    .font(.callout)
                    .foregroundStyle(Brand.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var fileActions: some View {
        if !model.demo {
            HStack(spacing: 8) {
                Button(tr("Open in Finder", "Ouvrir dans le Finder", "Öppna i Finder"), systemImage: "arrow.up.right") {
                    openInFinder(model.folder, directory: true)
                }
                .buttonStyle(.borderedProminent)
                .disabled(locatingFile)
                Button(tr("Refresh", "Actualiser", "Uppdatera"), systemImage: "arrow.clockwise") { browse(model.folder) }
                    .buttonStyle(.bordered)
                    .disabled(refreshing)
            }
        }
    }

    private var emptyFolder: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(tr("No file to show", "Aucun fichier à afficher", "Inga filer att visa"))
                .font(.headline)
            Text(tr("Drop your files in Finder. Files sent by the team arrive here too.", "Dépose tes fichiers dans le Finder. Les fichiers envoyés par l’équipe arrivent aussi ici.", "Lägg filer i Finder. Filer från teamet hamnar också här."))
                .font(.callout)
                .foregroundStyle(Brand.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
    }

    private func fileRow(_ file: WorkspaceFile) -> some View {
        HStack(spacing: 12) {
            Image(systemName: fileSymbol(file))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Brand.accent)
                .frame(width: 29, height: 29)
                .background(Brand.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)
            Text(file.name)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            if file.runsCode == true {
                Label(tr("Sensitive", "Sensible", "Känslig"), systemImage: "lock")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Brand.status(.review).foreground)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Brand.status(.review).background, in: Capsule())
                    .fixedSize()
                    .help(tr("Tools can run this file or load it as configuration.", "Ce fichier peut être exécuté ou chargé comme configuration par les outils.", "Verktyg kan köra filen eller läsa in den som konfiguration."))
                    .accessibilityLabel(tr("Sensitive file. Can be run or loaded as configuration.", "Fichier sensible. Peut être exécuté ou chargé comme configuration.", "Känslig fil. Kan köras eller läsas in som konfiguration."))
            }
            if !model.demo {
                Image(systemName: file.dir ? "chevron.right" : "arrow.up.right")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Brand.muted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func fileSymbol(_ file: WorkspaceFile) -> String {
        if file.dir { return "folder" }
        let suffix = (file.name as NSString).pathExtension.lowercased()
        guard let type = UTType(filenameExtension: suffix) else { return "doc" }
        if type.conforms(to: .sourceCode) || suffix == "json" { return "chevron.left.forwardslash.chevron.right" }
        if type.conforms(to: .pdf) { return "doc.richtext" }
        if type.conforms(to: .image) { return "photo" }
        if type.conforms(to: .movie) { return "film" }
        if type.conforms(to: .audio) { return "waveform" }
        if type.conforms(to: .archive) { return "doc.zipper" }
        if type.conforms(to: .text) || suffix == "md" { return "doc.text" }
        return "doc"
    }

    private var fileLocation: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(tr("Location of this workspace", "Emplacement de cet espace", "Arbetsytans plats")).font(.caption.weight(.medium))
            Text(space.root)
                .foregroundStyle(Brand.muted)
                .font(.caption.monospaced())
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
            if let finderError {
                Label(finderError, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(Brand.status(.block).foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var networkStorage: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 18) {
                serverDescription
                Spacer(minLength: 12)
                serverAction.fixedSize()
            }
            VStack(alignment: .leading, spacing: 11) {
                serverDescription
                serverAction
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Brand.rule).allowsHitTesting(false) }
    }

    private var serverDescription: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(tr("Network folders (NAS)", "Dossiers réseau (NAS)", "Nätverksmappar (NAS)"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(tr("Enter the SMB address your team gave you to open the share in Finder.", "Saisis l’adresse SMB fournie par ton équipe pour ouvrir le partage dans le Finder.", "Ange SMB-adressen från teamet för att öppna utdelningen i Finder."))
                .font(.callout)
                .foregroundStyle(Brand.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var serverAction: some View {
        Button(tr("Connect to a server", "Connecter un serveur", "Anslut till en server"), systemImage: "arrow.up.right") { showsServerConnection = true }
            .buttonStyle(.bordered)
    }

    private func browse(_ path: String) {
        guard !refreshing else { return }
        finderError = nil
        refreshing = true
        Task {
            defer { refreshing = false }
            await model.openFolder(path)
        }
    }

    private func openInFinder(_ relative: String, directory: Bool = false) {
        guard !locatingFile else { return }
        finderError = nil
        locatingFile = true
        let root = space.root
        let workspaceID = space.id
        Task {
            defer { locatingFile = false }
            let destination = await Task.detached {
                AccessDestination.local(root: root, relative: relative, directory: directory)
            }.value
            guard model.selected?.id == workspaceID else { return }
            guard let destination else {
                finderError = tr("This location is no longer available. Refresh the files or check that the volume is mounted.", "Cet emplacement n’est plus disponible. Actualise les fichiers ou vérifie que le volume est monté.", "Platsen är inte längre tillgänglig. Uppdatera filerna eller kontrollera att volymen är monterad.")
                return
            }
            if directory {
                if !NSWorkspace.shared.open(destination) {
                    finderError = tr("Finder could not open this folder.", "Le Finder n’a pas pu ouvrir ce dossier.", "Finder kunde inte öppna mappen.")
                }
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([destination])
            }
        }
    }
}

private struct ServerConnectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var addressFocused: Bool
    @State private var address = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(tr("Connect to a file server", "Connecter un serveur de fichiers", "Anslut till en filserver"))
                .font(.title2.weight(.medium))
                .accessibilityAddTraits(.isHeader)
            Text(tr("Paste the SMB address from your team. Finder uses the server’s own permissions and credentials.", "Colle l’adresse SMB fournie par ton équipe. Le Finder utilise les droits et identifiants du serveur.", "Klistra in SMB-adressen från teamet. Finder använder serverns egna behörigheter och inloggning."))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("Server address", "Adresse du serveur", "Serveradress")).font(.callout.weight(.medium))
                TextField("smb://nas.equipe.local/Projets", text: $address)
                    .textFieldStyle(.roundedBorder)
                    .focused($addressFocused)
                    .accessibilityLabel(tr("Server address", "Adresse du serveur", "Serveradress"))
                    .onChange(of: address) { error = nil }
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(Brand.status(.block).foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Spacer()
                Button(tr("Cancel", "Annuler", "Avbryt")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Continue in Finder", "Continuer dans le Finder", "Fortsätt i Finder"), action: connect)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 470)
        .onAppear { addressFocused = true }
    }

    private func connect() {
        guard let url = AccessDestination.smb(address) else {
            error = tr("Enter only the SMB address, for example smb://nas.team.local/Projects.", "Saisis uniquement l’adresse SMB, par exemple smb://nas.equipe.local/Projets.", "Ange bara SMB-adressen, till exempel smb://nas.team.local/Projekt.")
            addressFocused = true
            return
        }
        if NSWorkspace.shared.open(url) { dismiss() }
        else { error = tr("Finder could not open this address. Check the server name.", "Le Finder n’a pas pu ouvrir cette adresse. Vérifie le nom du serveur.", "Finder kunde inte öppna adressen. Kontrollera servernamnet.") }
    }
}

private enum AccessDestination {
    nonisolated static func local(root: String, relative: String, directory: Bool) -> URL? {
        guard root.hasPrefix("/"), root != "/" else { return nil }
        let components = relative.isEmpty ? [] : relative.split(separator: "/", omittingEmptySubsequences: false)
        guard components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
              relative.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }

        // Compare POSIX paths as the engine does, including macOS aliases such as /private/tmp.
        guard canonicalPath(root) == root else { return nil }
        let base = URL(fileURLWithPath: root, isDirectory: true)
        let destination = components.reduce(base) { $0.appendingPathComponent(String($1)) }
        guard canonicalPath(destination.path) == destination.path else { return nil }

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: destination.path, isDirectory: &isDirectory),
              isDirectory.boolValue == directory else { return nil }
        return destination
    }

    nonisolated private static func canonicalPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    nonisolated static func smb(_ address: String) -> URL? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.rangeOfCharacter(from: .controlCharacters) == nil,
              !trimmed.contains("\\"),
              var components = URLComponents(string: trimmed), components.scheme?.lowercased() == "smb",
              let host = components.host, !host.isEmpty,
              host.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
              !host.contains(where: { "/@\\%".contains($0) }),
              components.user == nil, components.password == nil, components.query == nil, components.fragment == nil,
              components.port.map({ 1...65535 ~= $0 }) ?? true else { return nil }

        let segments = components.percentEncodedPath.split(separator: "/")
        guard segments.allSatisfy({ segment in
            guard let decoded = segment.removingPercentEncoding else { return false }
            return decoded != "." && decoded != ".." && !decoded.contains("/") && !decoded.contains("\\")
                && decoded.rangeOfCharacter(from: .controlCharacters) == nil
        }) else { return nil }
        components.scheme = "smb"
        return components.url
    }
}
