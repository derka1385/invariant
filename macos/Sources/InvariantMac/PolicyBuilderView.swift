import SwiftUI

struct PolicyBuilderView: View {
    private enum Pane: String, CaseIterable, Identifiable {
        case rules = "Règles"
        case teams = "Équipes"
        case preview = "Aperçu"
        case history = "Historique"
        var id: Self { self }
    }

    private enum Confirmation: String, Identifiable {
        case activate, revoke
        var id: Self { self }
    }

    let model: WorkspaceModel
    let space: Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var overview: PolicyOverview?
    @State private var draft = PolicyDefinition()
    @State private var example = PolicyExample()
    @State private var preview: PolicyPreview?
    @State private var checkedDraft: PolicyDefinition?
    @State private var pane = Pane.rules
    @State private var confirmation: Confirmation?
    @State private var error: String?
    @State private var busy = false

    private var members: [PolicyMember] { overview?.members ?? [] }
    private var canActivate: Bool { preview != nil && checkedDraft == draft && !busy }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if overview != nil {
                Picker("Vue de la politique", selection: $pane) {
                    ForEach(Pane.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 484)
                .padding(.vertical, 12)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch pane {
                        case .rules: ruleForm
                        case .teams: teamForm
                        case .preview: previewForm
                        case .history: history
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 22)
                }
                .disabled(busy)
            } else {
                VStack(spacing: 12) {
                    if busy { ProgressView("Lecture de la politique…").controlSize(.small) }
                    else { Button("Réessayer") { perform(load) } }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
        .frame(width: 746, height: 666)
        .foregroundStyle(Brand.ink)
        .background(Brand.canvas)
        .interactiveDismissDisabled(busy)
        .task {
            guard overview == nil else { return }
            await run(load)
        }
        .confirmationDialog(confirmation == .revoke ? "Révoquer la politique active ?" : "Activer la politique vérifiée ?",
                            isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
                            titleVisibility: .visible, presenting: confirmation) { action in
            if action == .activate {
                Button("Activer la politique") { perform(activate) }
            } else {
                Button("Révoquer et bloquer la publication", role: .destructive) { perform(revoke) }
            }
        } message: { action in
            Text(action == .activate
                 ? "La révision s’applique aux nouvelles demandes. Les approbations en attente doivent être réévaluées."
                 : "L’équipe conserve les fichiers déjà publiés. Les nouvelles publications resteront bloquées jusqu’à l’activation d’une nouvelle révision.")
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "checklist.checked")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Brand.accent)
                .frame(width: 46, height: 46)
                .background(Brand.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Politique de publication")
                    .font(.title2.weight(.medium))
                    .accessibilityAddTraits(.isHeader)
                Text(overview?.workspace ?? space.name)
                    .font(.callout).foregroundStyle(Brand.muted)
            }
            Spacer()
            if let overview {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(overview.status.title).font(.callout.weight(.medium))
                    if overview.revision > 0 {
                        Text("Révision \(overview.revision)").font(.caption).foregroundStyle(Brand.muted)
                    }
                }
                Button("Recharger la politique", systemImage: "arrow.clockwise") { perform(load) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Remplace le brouillon par la dernière révision de l’espace")
                    .disabled(busy)
            }
        }
        .padding(22)
        .background(Brand.surface)
    }

    private var ruleForm: some View {
        Group {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    heading("Accès par opération")
                    caption("Une opération sans règle correspondante est bloquée. Autoriser laisse la demande poursuivre les contrôles de synchronisation.")
                }
                Spacer(minLength: 16)
                Menu("Ajouter un modèle", systemImage: "plus") {
                    Button("Autoriser la création et la modification") { addRule(.allow, [.create, .modify]) }
                    Button("Faire approuver les modifications") { addRule(.review, [.modify]) }
                    Button("Interdire les suppressions") { addRule(.deny, [.delete]) }
                    Button("Interdire toutes les opérations") { addRule(.deny, PolicyOperation.allCases) }
                }
                .disabled(draft.rules.count >= 40 || members.isEmpty)
            }

            ForEach($draft.rules) { $rule in
                let id = rule.id
                ruleEditor($rule, number: (draft.rules.firstIndex { $0.id == id } ?? 0) + 1)
            }
            if draft.rules.isEmpty {
                caption("Ajoute une règle pour choisir qui peut créer, modifier ou supprimer un fichier.")
            }

            HStack(alignment: .firstTextBaseline) {
                heading("Fichiers et dossiers protégés")
                Spacer()
                Button("Ajouter une protection", systemImage: "plus") { draft.protections.append(PolicyProtection()) }
                    .disabled(draft.protections.count >= 30)
            }
            caption("Une protection s’applique à tous les membres et peut imposer une approbation ou un refus supplémentaire.")
            ForEach($draft.protections) { $protection in
                let id = protection.id
                policyCard {
                    HStack {
                        Picker("Effet de la protection", selection: $protection.effect) {
                            Text(PolicyEffect.review.title).tag(PolicyEffect.review)
                            Text(PolicyEffect.deny.title).tag(PolicyEffect.deny)
                        }
                        Spacer()
                        Button("Retirer la protection", systemImage: "minus.circle") {
                            draft.protections.removeAll { $0.id == id }
                        }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                    scopeEditor(kind: $protection.kind, path: $protection.path, workspaceAllowed: false)
                }
            }
        }
    }

    private func ruleEditor(_ rule: Binding<PolicyRule>, number: Int) -> some View {
        let id = rule.wrappedValue.id
        return policyCard {
            HStack {
                Text("Règle \(number)").font(.callout.weight(.medium))
                Spacer()
                Button("Retirer la règle \(number)", systemImage: "minus.circle") {
                    draft.rules.removeAll { $0.id == id }
                }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            HStack(spacing: 14) {
                Picker("Pour", selection: rule.subject) {
                    ForEach(PolicySubject.allCases) { Text($0.title).tag($0) }
                }
                .onChange(of: rule.wrappedValue.subject) { _, subject in
                    rule.wrappedValue.subjectId = subject == .member ? members.first?.id ?? "" : draft.teams.first?.id ?? ""
                }
                if rule.wrappedValue.subject == .member {
                    memberPicker(rule.subjectId)
                } else {
                    Picker("Équipe", selection: rule.subjectId) {
                        if !draft.teams.contains(where: { $0.id == rule.wrappedValue.subjectId }) {
                            Text("Choisir une équipe").tag(rule.wrappedValue.subjectId)
                        }
                        ForEach(draft.teams) { Text($0.name.isEmpty ? "Équipe sans nom" : $0.name).tag($0.id) }
                    }
                }
                Spacer(minLength: 0)
            }
            scopeEditor(kind: rule.kind, path: rule.path, workspaceAllowed: true)
            HStack(spacing: 14) {
                ForEach(PolicyOperation.allCases) { op in
                    Toggle(op.title, isOn: includes(op, in: rule.operations))
                        .toggleStyle(.checkbox)
                }
                Spacer()
                Picker("Effet", selection: rule.effect) {
                    ForEach(PolicyEffect.allCases) { Text($0.title).tag($0) }
                }
            }
        }
    }

    private var teamForm: some View {
        Group {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    heading("Équipes de cet espace")
                    caption("Une règle d’équipe s’applique aux membres sélectionnés ci-dessous. L’appartenance prend effet avec la révision activée.")
                }
                Spacer()
                Button("Ajouter une équipe", systemImage: "plus") { draft.teams.append(PolicyTeam()) }
                    .disabled(draft.teams.count >= 12)
            }
            if draft.teams.isEmpty { caption("Regroupe des membres pour leur attribuer les mêmes règles.") }
            ForEach($draft.teams) { $team in
                let id = team.id
                policyCard {
                    HStack(spacing: 14) {
                        TextField("Nom de l’équipe", text: $team.name)
                        Button("Retirer l’équipe", systemImage: "minus.circle") {
                            draft.teams.removeAll { $0.id == id }
                        }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), alignment: .leading)], alignment: .leading, spacing: 8) {
                        ForEach(members) { member in
                            Toggle(member.name, isOn: includes(member.id, in: $team.members)).toggleStyle(.checkbox)
                        }
                        ForEach(team.members.filter { id in !members.contains(where: { $0.id == id }) }, id: \.self) { removed in
                            Toggle("Membre retiré", isOn: includes(removed, in: $team.members)).toggleStyle(.checkbox)
                        }
                    }
                }
            }
        }
    }

    private var previewForm: some View {
        Group {
            heading("Simuler une opération")
            caption("L’aperçu vérifie le brouillon avec Prolog. Une simulation décrit la décision de cette politique seule.")
            HStack(spacing: 14) {
                memberPicker($example.member)
                Picker("Opération", selection: $example.operation) {
                    ForEach(PolicyOperation.allCases) { Text($0.title).tag($0) }
                }
                TextField("Chemin à simuler (facultatif)", text: $example.path)
            }

            if let preview, checkedDraft == draft {
                policyCard {
                    Label("Révision \(preview.revision) validée par Prolog", systemImage: "checkmark.shield")
                        .foregroundStyle(Brand.accent)
                    if let result = preview.example {
                        Text(result.title).font(.callout.weight(.medium))
                        if !result.reasons.isEmpty {
                            Text(result.reasons.map(reasonLabel).joined(separator: " · ")).font(.callout).foregroundStyle(Brand.muted)
                        }
                    }
                    DisclosureGroup("Faits Prolog générés") {
                        ScrollView([.vertical, .horizontal]) {
                            Text(preview.facts).font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled).padding(10)
                        }
                        .frame(maxHeight: 208)
                        .background(Brand.canvas, in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            } else {
                caption("Vérifie le brouillon pour voir la révision et les faits générés.")
            }
        }
        .onChange(of: example.path) { _, _ in preview = nil }
        .onChange(of: example.member) { _, _ in preview = nil }
        .onChange(of: example.operation) { _, _ in preview = nil }
    }

    private var history: some View {
        Group {
            heading("Historique des révisions")
            if let overview, !overview.history.isEmpty {
                ForEach(overview.history) { entry in
                    policyCard {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Révision \(entry.revision)").font(.callout.weight(.medium))
                            Text(entry.status == .active ? "Activée" : "Révoquée").foregroundStyle(Brand.muted)
                            Spacer()
                            Text(entry.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(Brand.muted)
                        }
                        HStack {
                            Text(entry.author).font(.caption)
                            Spacer()
                            Text(entry.digest.prefix(12)).font(.system(.caption, design: .monospaced))
                                .foregroundStyle(Brand.muted)
                                .help(entry.digest)
                        }
                    }
                }
            } else {
                caption("Les activations et révocations apparaîtront ici avec leur auteur et leur empreinte.")
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(Brand.ink).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button("Fermer") { dismiss() }.keyboardShortcut(.cancelAction)
                if overview?.status == .active {
                    Button("Révoquer…") { confirmation = .revoke }
                }
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("Vérifier et prévisualiser") { perform(check) }
                    .disabled(overview == nil || draft.rules.isEmpty)
                Button("Activer…") { confirmation = .activate }
                    .buttonStyle(.borderedProminent).tint(Brand.accent)
                    .disabled(!canActivate)
            }
            .disabled(busy)
        }
        .padding(16)
        .background(Brand.surface)
    }

    private func scopeEditor(kind: Binding<PolicyScope>, path: Binding<String>, workspaceAllowed: Bool) -> some View {
        HStack {
            Picker("Portée", selection: kind) {
                ForEach(PolicyScope.allCases.filter { workspaceAllowed || $0 != .workspace }) { Text($0.title).tag($0) }
            }
            .onChange(of: kind.wrappedValue) { _, value in
                if value == .workspace { path.wrappedValue = "" }
            }
            if kind.wrappedValue != .workspace {
                TextField(kind.wrappedValue == .directory ? "Dossier relatif (ex. docs)" : "Fichier relatif (ex. docs/guide.md)", text: path)
            }
        }
    }

    private func memberPicker(_ selection: Binding<String>) -> some View {
        Picker("Membre", selection: selection) {
            if !members.contains(where: { $0.id == selection.wrappedValue }) {
                Text("Choisir un membre").tag(selection.wrappedValue)
            }
            ForEach(members) { Text($0.name).tag($0.id) }
        }
    }

    private func includes<Value: Equatable>(_ value: Value, in values: Binding<[Value]>) -> Binding<Bool> {
        Binding(get: { values.wrappedValue.contains(value) }, set: { enabled in
            if enabled && !values.wrappedValue.contains(value) { values.wrappedValue.append(value) }
            if !enabled { values.wrappedValue.removeAll { $0 == value } }
        })
    }

    private func policyCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Brand.rule).allowsHitTesting(false) }
    }

    private func heading(_ value: String) -> some View {
        Text(value).font(.headline.weight(.medium)).accessibilityAddTraits(.isHeader)
    }

    private func caption(_ value: String) -> some View {
        Text(value).font(.callout).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
    }

    private func reasonLabel(_ reason: String) -> String {
        switch reason {
        case "out_of_scope", "unknown_agent", "not_workspace_member", "op_not_permitted", "agent_not_active":
            "Aucune règle correspondante"
        case "publication_forbidden": "Règle d’interdiction"
        case "publication_review": "Règle d’approbation"
        case "protected_file": "Chemin protégé"
        case "protected_no_review": "Chemin interdit"
        default: reason
        }
    }

    private func addRule(_ effect: PolicyEffect, _ operations: [PolicyOperation]) {
        draft.rules.append(PolicyRule(subjectId: members.first?.id ?? "", operations: operations, effect: effect))
    }

    private func perform(_ action: @escaping () async throws -> Void) {
        Task { await run(action) }
    }

    private func run(_ action: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do { try await action() }
        catch is CancellationError {}
        catch { self.error = error.localizedDescription }
    }

    private func install(_ latest: PolicyOverview) {
        overview = latest
        draft = latest.definition
        if !latest.members.contains(where: { $0.id == example.member }) { example.member = latest.members.first?.id ?? "" }
        preview = nil
        checkedDraft = nil
    }

    private func load() async throws {
        install(try await model.workspacePolicy(for: space.id))
    }

    private func check() async throws {
        guard let overview else { return }
        let definition = draft
        let sample = example.path.isEmpty ? nil : example
        preview = try await model.previewPolicy(PolicySubmission(id: space.id, expectedRevision: overview.revision,
                                                                  definition: definition, example: sample))
        checkedDraft = definition
        pane = .preview
    }

    private func activate() async throws {
        guard let overview, let preview, checkedDraft == draft else { return }
        install(try await model.activatePolicy(PolicySubmission(id: space.id, expectedRevision: overview.revision,
                                                                  definition: draft, ticket: preview.ticket)))
        pane = .history
    }

    private func revoke() async throws {
        guard let overview else { return }
        install(try await model.revokePolicy(for: space.id, revision: overview.revision))
        pane = .history
    }
}
