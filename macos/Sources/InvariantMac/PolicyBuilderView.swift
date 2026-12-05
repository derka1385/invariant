import SwiftUI

struct PolicyBuilderView: View {
    private enum Pane: String, CaseIterable, Identifiable {
        case rules = "Règles"
        case teams = "Équipes"
        case preview = "Aperçu"
        case history = "Historique"
        var id: Self { self }
        var title: String {
            switch self {
            case .rules: tr("Rules", "Règles", "Regler")
            case .teams: tr("Teams", "Équipes", "Team")
            case .preview: tr("Preview", "Aperçu", "Förhandsvisning")
            case .history: tr("History", "Historique", "Historik")
            }
        }
    }

    private enum Confirmation: String, Identifiable {
        case activate, revoke
        var id: Self { self }
    }

    let model: WorkspaceModel
    let space: Workspace
    /// Shown as a page in the main window rather than a sheet.
    var embedded = false
    /// Called with the host's answer after an activation or revocation.
    var onPublished: ((PolicyOverview) -> Void)? = nil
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
                Picker(tr("Policy view", "Vue de la politique", "Policyvy"), selection: $pane) {
                    ForEach(Pane.allCases) { Text($0.title).tag($0) }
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
                    if busy { ProgressView(tr("Reading the policy…", "Lecture de la politique…", "Läser policyn…")).controlSize(.small) }
                    else { Button(tr("Try again", "Réessayer", "Försök igen")) { perform(load) } }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
        .frame(width: embedded ? nil : 746, height: embedded ? nil : 666)
        .foregroundStyle(Brand.ink)
        .background(Brand.canvas)
        .interactiveDismissDisabled(busy)
        .task {
            guard overview == nil else { return }
            await run(load)
        }
        .confirmationDialog(confirmation == .revoke ? tr("Revoke the active policy?", "Révoquer la politique active ?", "Återkalla den aktiva policyn?") : tr("Activate the checked policy?", "Activer la politique vérifiée ?", "Aktivera den kontrollerade policyn?"),
                            isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
                            titleVisibility: .visible, presenting: confirmation) { action in
            if action == .activate {
                Button(tr("Activate policy", "Activer la politique", "Aktivera policy")) { perform(activate) }
            } else {
                Button(tr("Revoke and block publication", "Révoquer et bloquer la publication", "Återkalla och blockera publicering"), role: .destructive) { perform(revoke) }
            }
            Button(tr("Cancel", "Annuler", "Avbryt"), role: .cancel) {}
        } message: { action in
            Text(action == .activate
                 ? tr("The revision applies to new requests. Pending approvals must be re-evaluated.", "La révision s’applique aux nouvelles demandes. Les approbations en attente doivent être réévaluées.", "Revisionen gäller nya förfrågningar. Väntande godkännanden måste omprövas.")
                 : tr("The team keeps files already published. New publications stay blocked until a new revision is activated.", "L’équipe conserve les fichiers déjà publiés. Les nouvelles publications resteront bloquées jusqu’à l’activation d’une nouvelle révision.", "Teamet behåller redan publicerade filer. Nya publiceringar blockeras tills en ny revision aktiveras."))
        }
    }

    private var header: some View { standaloneHeader }

    private var standaloneHeader: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if let revision = overview?.revision, revision > 0 {
                        Text("R\(revision)").font(Typo.display(26, .regular)).foregroundStyle(Brand.faint).monospacedDigit()
                    }
                    Text(tr("Policy Builder", "Politique de publication", "Policyverktyg"))
                        .font(Typo.display(26)).tracking(-0.5)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(tr("The rules that decide what is published, held for approval or refused.",
                        "Les règles qui décident ce qui est publié, retenu pour approbation ou refusé.",
                        "Reglerna som avgör vad som publiceras, hålls för godkännande eller nekas."))
                    .font(Typo.body).foregroundStyle(Brand.muted)
                ScopeMark(scope: .workspace(overview?.workspace ?? space.name))
                    .font(Typo.caption.weight(.medium)).foregroundStyle(Brand.faint)
            }
            Spacer()
            if let overview {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(overview.status.title).font(.callout.weight(.medium))
                    if overview.revision > 0 {
                        Text(tr("Revision \(overview.revision)", "Révision \(overview.revision)", "Revision \(overview.revision)")).font(.caption).foregroundStyle(Brand.muted)
                    }
                }
                Button(tr("Reload policy", "Recharger la politique", "Läs om policyn"), systemImage: "arrow.clockwise") { perform(load) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help(tr("Replaces the draft with the workspace’s latest revision", "Remplace le brouillon par la dernière révision de l’espace", "Ersätter utkastet med arbetsytans senaste revision"))
                    .disabled(busy)
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 22)
        .background(Brand.surface)
    }

    private var ruleForm: some View {
        Group {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    heading(tr("Access by operation", "Accès par opération", "Åtkomst per operation"))
                    caption(tr("An operation with no matching rule is blocked. Allow lets the request continue through the sync checks.", "Une opération sans règle correspondante est bloquée. Autoriser laisse la demande poursuivre les contrôles de synchronisation.", "En operation utan matchande regel blockeras. Tillåt låter begäran gå vidare till synkkontrollerna."))
                }
                Spacer(minLength: 16)
                Menu(tr("Add a template", "Ajouter un modèle", "Lägg till mall"), systemImage: "plus") {
                    Button(tr("Allow create and modify", "Autoriser la création et la modification", "Tillåt skapa och ändra")) { addRule(.allow, [.create, .modify]) }
                    Button(tr("Require approval for modifications", "Faire approuver les modifications", "Kräv godkännande för ändringar")) { addRule(.review, [.modify]) }
                    Button(tr("Forbid deletions", "Interdire les suppressions", "Förbjud borttagningar")) { addRule(.deny, [.delete]) }
                    Button(tr("Forbid every operation", "Interdire toutes les opérations", "Förbjud alla operationer")) { addRule(.deny, PolicyOperation.allCases) }
                }
                .disabled(draft.rules.count >= 40 || members.isEmpty)
            }

            ForEach($draft.rules) { $rule in
                let id = rule.id
                ruleEditor($rule, number: (draft.rules.firstIndex { $0.id == id } ?? 0) + 1)
            }
            if draft.rules.isEmpty {
                caption(tr("Add a rule to choose who can create, modify or delete a file.", "Ajoute une règle pour choisir qui peut créer, modifier ou supprimer un fichier.", "Lägg till en regel för vem som får skapa, ändra eller ta bort en fil."))
            }

            HStack(alignment: .firstTextBaseline) {
                heading(tr("Protected files and folders", "Fichiers et dossiers protégés", "Skyddade filer och mappar"))
                Spacer()
                Button(tr("Add a protection", "Ajouter une protection", "Lägg till skydd"), systemImage: "plus") { draft.protections.append(PolicyProtection()) }
                    .disabled(draft.protections.count >= 30)
            }
            caption(tr("A protection applies to every member and can add an approval or a refusal.", "Une protection s’applique à tous les membres et peut imposer une approbation ou un refus supplémentaire.", "Ett skydd gäller alla medlemmar och kan kräva godkännande eller neka."))
            ForEach($draft.protections) { $protection in
                let id = protection.id
                policyCard {
                    HStack {
                        Picker(tr("Protection effect", "Effet de la protection", "Skyddets effekt"), selection: $protection.effect) {
                            Text(PolicyEffect.review.title).tag(PolicyEffect.review)
                            Text(PolicyEffect.deny.title).tag(PolicyEffect.deny)
                        }
                        Spacer()
                        Button(tr("Remove protection", "Retirer la protection", "Ta bort skydd"), systemImage: "minus.circle") {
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
                Text(tr("Rule \(number)", "Règle \(number)", "Regel \(number)")).font(.callout.weight(.medium))
                Spacer()
                Button(tr("Remove rule \(number)", "Retirer la règle \(number)", "Ta bort regel \(number)"), systemImage: "minus.circle") {
                    draft.rules.removeAll { $0.id == id }
                }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            HStack(spacing: 14) {
                Picker(tr("For", "Pour", "För"), selection: rule.subject) {
                    ForEach(PolicySubject.allCases) { Text($0.title).tag($0) }
                }
                .onChange(of: rule.wrappedValue.subject) { _, subject in
                    rule.wrappedValue.subjectId = subject == .member ? members.first?.id ?? "" : draft.teams.first?.id ?? ""
                }
                if rule.wrappedValue.subject == .member {
                    memberPicker(rule.subjectId)
                } else {
                    Picker(tr("Team", "Équipe", "Team"), selection: rule.subjectId) {
                        if !draft.teams.contains(where: { $0.id == rule.wrappedValue.subjectId }) {
                            Text(tr("Choose a team", "Choisir une équipe", "Välj team")).tag(rule.wrappedValue.subjectId)
                        }
                        ForEach(draft.teams) { Text($0.name.isEmpty ? tr("Unnamed team", "Équipe sans nom", "Namnlöst team") : $0.name).tag($0.id) }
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
                Picker(tr("Effect", "Effet", "Effekt"), selection: rule.effect) {
                    ForEach(PolicyEffect.allCases) { Text($0.title).tag($0) }
                }
            }
        }
    }

    private var teamForm: some View {
        Group {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    heading(tr("Teams in this workspace", "Équipes de cet espace", "Team i arbetsytan"))
                    caption(tr("A team rule applies to the members selected below. Membership takes effect with the activated revision.", "Une règle d’équipe s’applique aux membres sélectionnés ci-dessous. L’appartenance prend effet avec la révision activée.", "En teamregel gäller medlemmarna nedan. Medlemskap gäller från den aktiverade revisionen."))
                }
                Spacer()
                Button(tr("Add a team", "Ajouter une équipe", "Lägg till team"), systemImage: "plus") { draft.teams.append(PolicyTeam()) }
                    .disabled(draft.teams.count >= 12)
            }
            if draft.teams.isEmpty { caption(tr("Group members to give them the same rules.", "Regroupe des membres pour leur attribuer les mêmes règles.", "Gruppera medlemmar för att ge dem samma regler.")) }
            ForEach($draft.teams) { $team in
                let id = team.id
                policyCard {
                    HStack(spacing: 14) {
                        TextField(tr("Team name", "Nom de l’équipe", "Teamnamn"), text: $team.name)
                        Button(tr("Remove team", "Retirer l’équipe", "Ta bort team"), systemImage: "minus.circle") {
                            draft.teams.removeAll { $0.id == id }
                        }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), alignment: .leading)], alignment: .leading, spacing: 8) {
                        ForEach(members) { member in
                            Toggle(member.name, isOn: includes(member.id, in: $team.members)).toggleStyle(.checkbox)
                        }
                        ForEach(team.members.filter { id in !members.contains(where: { $0.id == id }) }, id: \.self) { removed in
                            Toggle(tr("Removed member", "Membre retiré", "Borttagen medlem"), isOn: includes(removed, in: $team.members)).toggleStyle(.checkbox)
                        }
                    }
                }
            }
        }
    }

    private var previewForm: some View {
        Group {
            heading(tr("Simulate an operation", "Simuler une opération", "Simulera en operation"))
            caption(tr("The preview checks the draft with Prolog. A simulation describes this policy’s decision alone.", "L’aperçu vérifie le brouillon avec Prolog. Une simulation décrit la décision de cette politique seule.", "Förhandsgranskningen kontrollerar utkastet med Prolog. En simulering visar bara denna policys beslut."))
            HStack(spacing: 14) {
                memberPicker($example.member)
                Picker(tr("Operation", "Opération", "Operation"), selection: $example.operation) {
                    ForEach(PolicyOperation.allCases) { Text($0.title).tag($0) }
                }
                TextField(tr("Path to simulate (optional)", "Chemin à simuler (facultatif)", "Sökväg att simulera (valfritt)"), text: $example.path)
            }

            if let preview, checkedDraft == draft {
                policyCard {
                    Label(tr("Revision \(preview.revision) validated by Prolog", "Révision \(preview.revision) validée par Prolog", "Revision \(preview.revision) validerad av Prolog"), systemImage: "checkmark.shield")
                        .foregroundStyle(Brand.accent)
                    if let result = preview.example {
                        Text(result.title).font(.callout.weight(.medium))
                        if !result.reasons.isEmpty {
                            Text(result.reasons.map(reasonLabel).joined(separator: " · ")).font(.callout).foregroundStyle(Brand.muted)
                        }
                    }
                    DisclosureGroup(tr("Generated Prolog facts", "Faits Prolog générés", "Genererade Prolog-fakta")) {
                        ScrollView([.vertical, .horizontal]) {
                            Text(preview.facts).font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled).padding(10)
                        }
                        .frame(maxHeight: 208)
                        .background(Brand.canvas, in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            } else {
                caption(tr("Check the draft to see the revision and generated facts.", "Vérifie le brouillon pour voir la révision et les faits générés.", "Kontrollera utkastet för att se revision och genererade fakta."))
            }
        }
        .onChange(of: example.path) { _, _ in preview = nil }
        .onChange(of: example.member) { _, _ in preview = nil }
        .onChange(of: example.operation) { _, _ in preview = nil }
    }

    private var history: some View {
        Group {
            heading(tr("Revision history", "Historique des révisions", "Revisionshistorik"))
            if let overview, !overview.history.isEmpty {
                ForEach(overview.history) { entry in
                    policyCard {
                        HStack(alignment: .firstTextBaseline) {
                            Text(tr("Revision \(entry.revision)", "Révision \(entry.revision)", "Revision \(entry.revision)")).font(.callout.weight(.medium))
                            Text(entry.status == .active ? tr("Activated", "Activée", "Aktiverad") : tr("Revoked", "Révoquée", "Återkallad")).foregroundStyle(Brand.muted)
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
                caption(tr("Activations and revocations appear here with their author and digest.", "Les activations et révocations apparaîtront ici avec leur auteur et leur empreinte.", "Aktiveringar och återkallelser visas här med författare och kontrollsumma."))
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
                if !embedded {
                    Button(tr("Close", "Fermer", "Stäng")) { dismiss() }.keyboardShortcut(.cancelAction)
                }
                if overview?.status == .active {
                    Button(tr("Revoke…", "Révoquer…", "Återkalla…")) { confirmation = .revoke }
                }
                if overview != nil && draft.rules.isEmpty {
                    Text(tr("Add at least one access rule to check the draft.",
                            "Ajoute au moins une règle d’accès pour vérifier le brouillon.",
                            "Lägg till minst en åtkomstregel för att kontrollera utkastet."))
                        .font(.callout).foregroundStyle(Brand.muted)
                }
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button(tr("Check and preview", "Vérifier et prévisualiser", "Kontrollera och förhandsgranska")) { perform(check) }
                    .disabled(overview == nil || draft.rules.isEmpty)
                Button(tr("Activate…", "Activer…", "Aktivera…")) { confirmation = .activate }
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
            Picker(tr("Scope", "Portée", "Omfattning"), selection: kind) {
                ForEach(PolicyScope.allCases.filter { workspaceAllowed || $0 != .workspace }) { Text($0.title).tag($0) }
            }
            .onChange(of: kind.wrappedValue) { _, value in
                if value == .workspace { path.wrappedValue = "" }
            }
            if kind.wrappedValue != .workspace {
                TextField(kind.wrappedValue == .directory ? tr("Relative folder (e.g. docs)", "Dossier relatif (ex. docs)", "Relativ mapp (t.ex. docs)") : tr("Relative file (e.g. docs/guide.md)", "Fichier relatif (ex. docs/guide.md)", "Relativ fil (t.ex. docs/guide.md)"), text: path)
            }
        }
    }

    private func memberPicker(_ selection: Binding<String>) -> some View {
        Picker(tr("Member", "Membre", "Medlem"), selection: selection) {
            if !members.contains(where: { $0.id == selection.wrappedValue }) {
                Text(tr("Choose a member", "Choisir un membre", "Välj medlem")).tag(selection.wrappedValue)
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
            tr("No matching rule", "Aucune règle correspondante", "Ingen matchande regel")
        case "publication_forbidden": tr("Deny rule", "Règle d’interdiction", "Nekande regel")
        case "publication_review": tr("Approval rule", "Règle d’approbation", "Godkännanderegel")
        case "protected_file": tr("Protected path", "Chemin protégé", "Skyddad sökväg")
        case "protected_no_review": tr("Forbidden path", "Chemin interdit", "Förbjuden sökväg")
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
        if let overview = self.overview { onPublished?(overview) }
    }

    private func revoke() async throws {
        guard let overview else { return }
        install(try await model.revokePolicy(for: space.id, revision: overview.revision))
        pane = .history
        if let overview = self.overview { onPublished?(overview) }
    }
}
