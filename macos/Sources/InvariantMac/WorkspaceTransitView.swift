import SwiftUI

struct WorkspaceTransitView: View {
    let model: WorkspaceModel
    let space: Workspace
    let showReview: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var snapshot: WorkspaceTransit?
    @State private var problem: String?
    @State private var working = false
    @State private var confirmation: TransitMode?
    @State private var journalExpanded = false

    private var displayedSnapshot: WorkspaceTransit? { model.demo ? .example : snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Les fichiers de ce Mac").font(.title2.weight(.medium)).accessibilityAddTraits(.isHeader)
                    Text("Suis les envois, les réceptions et les fichiers qui demandent ton attention.")
                        .font(.callout).foregroundStyle(Brand.muted)
                }
                Spacer()
                if let snapshot, snapshot.available, !model.demo {
                    Menu {
                        ForEach(TransitMode.allCases) { mode in
                            Button {
                                if snapshot.deletionHold && mode != .paused { confirmation = mode }
                                else { changeMode(mode) }
                            } label: {
                                if snapshot.mode == mode { Label(mode.title, systemImage: "checkmark") }
                                else { Text(mode.title) }
                            }
                        }
                    } label: {
                        Label(snapshot.mode.title, systemImage: snapshot.mode == .paused ? "pause.circle" : "arrow.clockwise")
                    }
                    .disabled(working)
                    .help("Règle la cadence de synchronisation de ce Mac")
                }
            }

            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(Brand.status(.review).foreground)
            }

            if let snapshot = displayedSnapshot {
                statusBand(snapshot)
                if snapshot.transfer != nil || !snapshot.pending.isEmpty || !snapshot.conflicts.isEmpty {
                    activity(snapshot)
                }
                if !snapshot.errors.isEmpty {
                    attention(snapshot.errors)
                }
                terminal(snapshot.journal)
            } else if problem == nil {
                ProgressView("Lecture de la file de transferts…").controlSize(.small)
            }
        }
        .task(id: space.id) {
            guard !model.demo else { return }
            while !Task.isCancelled {
                if !working {
                    do {
                        let current = try await model.transit(for: space.id)
                        if !working && !Task.isCancelled { snapshot = current; problem = nil }
                    } catch is CancellationError {
                        return
                    } catch {
                        if !working && !Task.isCancelled { problem = error.localizedDescription }
                    }
                }
                do { try await Task.sleep(for: .seconds(1)) } catch { break }
            }
        }
        .confirmationDialog("Reprendre après les suppressions détectées ?", isPresented: Binding(
            get: { confirmation != nil },
            set: { if !$0 { confirmation = nil } }
        )) {
            if let confirmation {
                Button("Reprendre les transferts", role: .destructive) {
                    changeMode(confirmation, confirmed: true)
                    self.confirmation = nil
                }
            }
            Button("Annuler", role: .cancel) { confirmation = nil }
        } message: {
            Text("Les suppressions encore présentes dans ce dossier seront soumises au contrôle de synchronisation.")
        }
    }

    private func statusBand(_ snapshot: WorkspaceTransit) -> some View {
        let paused = snapshot.mode == .paused
        let live = snapshot.available && snapshot.online && !paused
        let title: String = if !snapshot.available { "Dossier indisponible" }
            else if paused { "Transferts en pause" }
            else if !snapshot.online { "Synchronisation hors ligne" }
            else if snapshot.transfer != nil { "Transfert en cours" }
            else { "Synchronisation active" }
        return HStack(spacing: 12) {
            Image(systemName: paused ? "pause.circle.fill" : live ? "circle.fill" : "circle")
                .foregroundStyle(live ? Color(red: 0.52, green: 0.86, blue: 0.73) : Brand.paper)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(paused ? "La reprise rattrape les changements. Un échange déjà engagé peut se terminer."
                            : "Ce réglage s’applique aux transferts de ce Mac.")
                    .font(.caption).foregroundStyle(Brand.paper.opacity(0.78))
            }
            Spacer()
            if !model.demo, snapshot.available, !paused {
                Button("Mettre en pause", systemImage: "pause") { changeMode(.paused) }
                    .buttonStyle(.bordered).tint(Brand.paper).disabled(working)
            } else if !model.demo, snapshot.available {
                Button("Reprendre", systemImage: "play") {
                    if snapshot.deletionHold { confirmation = .live }
                    else { changeMode(.live) }
                }
                .buttonStyle(.bordered).tint(Brand.paper).disabled(working)
            }
        }
        .padding(16)
        .foregroundStyle(Brand.paper)
        .background(Brand.hero, in: RoundedRectangle(cornerRadius: 12))
    }

    private func activity(_ snapshot: WorkspaceTransit) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("File de transferts")
                .font(.headline).accessibilityAddTraits(.isHeader)
                .padding(14)
            if let transfer = snapshot.transfer {
                transferRows(transfer.paths, status: transfer.direction == "send" ? .sending : .receiving)
            }
            transferRows(snapshot.pending, status: .pending)
            transferRows(snapshot.conflicts, status: .conflict)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Brand.rule).allowsHitTesting(false) }
    }

    private func transferRows(_ paths: [String], status: TransferStatus) -> some View {
        ForEach(paths, id: \.self) { path in
            Divider().padding(.horizontal, 14)
            HStack(spacing: 10) {
                Image(systemName: status.symbol)
                    .frame(width: 17)
                    .foregroundStyle(status.color)
                    .accessibilityHidden(true)
                Text(path)
                    .font(.system(.callout, design: .monospaced))
                    .lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled)
                Spacer(minLength: 8)
                Text(status.title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(status.color)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(status.background, in: Capsule())
                    .fixedSize()
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .accessibilityElement(children: .combine)
        }
    }

    private func attention(_ issues: [WorkspaceTransit.Issue]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("À vérifier", systemImage: "exclamationmark.circle").font(.headline)
                Spacer()
                if !model.demo {
                    Button("Ouvrir les modifications", systemImage: "arrow.up.right", action: showReview).buttonStyle(.borderless)
                }
            }
            ForEach(issues, id: \.path) { issue in
                DisclosureGroup {
                    Text(issue.message).font(.callout).foregroundStyle(Brand.muted)
                        .textSelection(.enabled).padding(.bottom, 6)
                } label: {
                    Label(issue.path.isEmpty ? "Synchronisation" : issue.path, systemImage: "exclamationmark.circle")
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Brand.status(.review).foreground)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private func terminal(_ lines: [String]) -> some View {
        let visible = journalEntries(lines).prefix(journalExpanded ? 40 : 9)

        return VStack(alignment: .leading, spacing: 0) {
            Text("Journal de ce Mac").font(.headline).accessibilityAddTraits(.isHeader)
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.08))
            VStack(alignment: .leading, spacing: 8) {
                if lines.isEmpty {
                    Text("Les premiers transferts apparaîtront ici.")
                        .font(.callout)
                        .foregroundStyle(Brand.paper.opacity(0.78))
                }
                ForEach(visible) { entry in
                    Text(entry.line).textSelection(.enabled).foregroundStyle(ink(entry.line))
                        .transition(reduceMotion ? .identity : .asymmetric(
                            insertion: .move(edge: .top).combined(with: .opacity),
                            removal: .opacity
                        ))
                }
                if lines.count > 9 {
                    Button(journalExpanded ? "Voir moins" : "Afficher toutes les lignes") { journalExpanded.toggle() }
                        .buttonStyle(.borderless).tint(Brand.paper)
                }
            }
            .font(.system(.callout, design: .monospaced))
            .padding(14)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: lines)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Brand.paper)
        .background(Brand.hero, in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func journalEntries(_ lines: [String]) -> [JournalEntry] {
        // Number duplicate messages from oldest to newest so new lines don't reuse a visible row.
        var occurrences: [String: Int] = [:]
        return lines.reversed().map { line in
            occurrences[line, default: 0] += 1
            return JournalEntry(line: line, occurrence: occurrences[line, default: 0])
        }.reversed()
    }

    private func ink(_ line: String) -> Color {
        if line.contains(" ↑ ") { return Color(red: 0.67, green: 0.75, blue: 1) }
        if line.contains(" ↓ ") { return Color(red: 0.52, green: 0.86, blue: 0.73) }
        if line.contains(" INVARIANT ") || line.contains(" failed") { return Color(red: 1, green: 0.81, blue: 0.55) }
        return Brand.paper.opacity(0.76)
    }

    private func changeMode(_ mode: TransitMode, confirmed: Bool = false) {
        guard !working else { return }
        working = true
        problem = nil
        Task {
            defer { working = false }
            do { snapshot = try await model.transit(for: space.id, mode: mode, confirmed: confirmed) }
            catch { problem = error.localizedDescription }
        }
    }
}

private enum TransferStatus {
    case sending, receiving, pending, conflict

    var title: String {
        switch self {
        case .sending: "Envoi ou validation"
        case .receiving: "Réception"
        case .pending: "En attente"
        case .conflict: "En conflit"
        }
    }

    var symbol: String {
        switch self {
        case .sending: "arrow.up.circle"
        case .receiving: "arrow.down.circle"
        case .pending: "clock"
        case .conflict: "arrow.triangle.branch"
        }
    }

    var color: Color {
        switch self {
        case .sending, .receiving: Brand.accent
        case .pending: Brand.muted
        case .conflict: Brand.status(.review).foreground
        }
    }

    var background: Color {
        switch self {
        case .sending, .receiving: Brand.accent.opacity(0.10)
        case .pending: Brand.canvas
        case .conflict: Brand.status(.review).background
        }
    }
}

private struct JournalEntry: Identifiable, Hashable {
    let line: String
    let occurrence: Int
    var id: Self { self }
}

private extension WorkspaceTransit {
    static var example: Self {
        Self(mode: .live, online: true, available: true,
             transfer: Transfer(direction: "send", paths: ["Design/composants.json"]), deletionHold: false,
             pending: ["Guides/accueil.md"], conflicts: ["Guides/prise-en-main.md"], errors: [],
             journal: ["09:42:18 ↑ design/tokens.json (v3)", "09:41:06 ↓ Guides/prise-en-main.md", "09:40:00 Connexion à l’hôte"])
    }
}
