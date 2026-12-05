import SwiftUI

struct DecisionDetail: View {
    let event: DecisionEvent
    let host: Host
    var compact = false
    @State private var confirmApprove = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if compact {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(event.fileName).font(.title2.weight(.medium)).accessibilityAddTraits(.isHeader)
                        Text(event.path).font(.callout.monospaced()).foregroundStyle(Brand.muted).textSelection(.enabled)
                    }
                } else {
                    header
                }
                explanation
                if let pending = event.pending {
                    review(pending)
                }
                evidence
                context
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(26)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Brand.canvas)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(event.decision.title, systemImage: event.decision.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.paper)
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .overlay {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Brand.paper.opacity(0.55), lineWidth: 1)
                }
            Text(event.fileName)
                .font(.system(size: 31, weight: .medium))
                .tracking(-0.9)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            Text(event.path)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(Brand.paper.opacity(0.84))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .foregroundStyle(Brand.paper)
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 146, alignment: .leading)
        .background(alignment: .trailing) {
            GeometryReader { geometry in
                ZStack(alignment: .trailing) {
                    Brand.hero
                    if let cover = Brand.cover {
                        Image(nsImage: cover)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                            .accessibilityHidden(true)
                    }
                    LinearGradient(
                        stops: [
                            .init(color: Brand.hero, location: 0),
                            .init(color: Brand.hero.opacity(0.93), location: 0.49),
                            .init(color: Brand.hero.opacity(0.16), location: 1)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(event.status)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Brand.ink)
                .accessibilityAddTraits(.isHeader)
            Text(tr("Reason from the first check", "Motif du contrôle initial", "Motivering från första kontrollen"))
                .font(.caption.weight(.medium))
                .foregroundStyle(Brand.muted)
            Text(event.reason)
                .font(.body)
                .foregroundStyle(Brand.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func review(_ pending: Overview.Pending) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let diff = pending.diff {
                ScrollView {
                    Text(diff.isEmpty ? AttributedString(tr("No line changed", "Aucune ligne modifiée", "Inga rader ändrade")) : colored(diff))
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .frame(minHeight: 54, maxHeight: 156)
                .fixedSize(horizontal: false, vertical: true)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 7))
                .accessibilityLabel(tr("Proposed content", "Contenu proposé", "Föreslaget innehåll"))
            } else {
                Label(tr("This content cannot be shown here. Check it on the author’s Mac before approving.", "Ce contenu ne peut pas être affiché ici. Vérifie-le sur le Mac de l’auteur avant de l’approuver.", "Innehållet kan inte visas här. Kontrollera det på upphovspersonens Mac innan du godkänner."), systemImage: "eye.slash")
                    .foregroundStyle(Brand.muted)
            }

            if host.overview?.admin != true {
                Text(tr("The workspace owner can answer this request.", "Le responsable de l’espace peut répondre à cette demande.", "Arbetsytans ägare kan besvara begäran."))
                    .foregroundStyle(Brand.muted)
            } else {
                if event.groupSize > 1 {
                    Text(tr("Your decision applies to both operations of the rename.", "Ta décision s’applique aux deux opérations du renommage.", "Ditt beslut gäller båda delarna av namnbytet."))
                        .foregroundStyle(Brand.muted)
                }
                if !pending.approvable {
                    Text(tr("This change is in conflict. Resolve the conflict before approving it.", "Cette modification est en conflit. Résous le conflit avant de l’approuver.", "Ändringen är i konflikt. Lös konflikten innan du godkänner."))
                        .foregroundStyle(Brand.muted)
                }
                HStack(spacing: 10) {
                    Button(tr("Approve and publish", "Approuver et publier", "Godkänn och publicera")) { confirmApprove = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(!pending.approvable || host.busy || host.problem != nil)
                    Button(tr("Reject", "Rejeter", "Avvisa"), role: .destructive) { Task { await host.reject(pending.event) } }
                        .disabled(host.busy || host.problem != nil)
                    Spacer()
                    Text(tr("Expires at ", "Expire à ", "Går ut ") + Date(timeIntervalSince1970: pending.expires / 1000).formatted(.dateTime.hour().minute()))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Brand.muted)
                }
            }
        }
        .confirmationDialog(tr("Publish \(event.fileName) to every member?", "Publier \(event.fileName) pour tous les membres ?", "Publicera \(event.fileName) för alla medlemmar?"), isPresented: $confirmApprove) {
            Button(tr("Approve and publish", "Approuver et publier", "Godkänn och publicera")) { Task { await host.approve(pending.event) } }
            Button(tr("Cancel", "Annuler", "Avbryt"), role: .cancel) {}
        } message: {
            Text(tr("\(event.actor)’s change will be sent to every member’s folder.", "La modification de \(event.actor) sera envoyée aux dossiers des membres.", "Ändringen från \(event.actor) skickas till medlemmarnas mappar."))
        }
    }

    /// Added lines in the allow colour, removed lines in the block colour, so a reviewer sees what changes.
    private func colored(_ diff: String) -> AttributedString {
        var out = AttributedString()
        for (i, line) in diff.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            var part = AttributedString((i == 0 ? "" : "\n") + line)
            if line.hasPrefix("+") { part.foregroundColor = Brand.status(.allow).foreground }
            if line.hasPrefix("-") { part.foregroundColor = Brand.status(.block).foreground }
            out += part
        }
        return out
    }

    private var evidence: some View {
        HStack(alignment: .top, spacing: 1) {
            evidenceField(tr("Sharing rule", "Règle de partage", "Delningsregel"), value: event.policyVerdict, note: event.policyRule)
            evidenceField(tr("Risk assessment", "Évaluation du risque", "Riskbedömning"), value: event.detectorVerdict, note: event.detectorModel)
        }
        .padding(1)
        .background(Brand.rule)
        .clipShape(RoundedRectangle(cornerRadius: 7))
    }

    private func evidenceField(_ title: String, value: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.callout)
                .foregroundStyle(Brand.muted)
            Text(value)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Brand.ink)
            Text(note)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(Brand.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Brand.surface)
        .accessibilityElement(children: .combine)
    }

    private var context: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(tr("Change details", "Détails de la modification", "Ändringsdetaljer"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Divider().overlay(Brand.rule)
            Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 10) {
                contextRow(tr("Member", "Membre", "Medlem"), value: event.actor)
                contextRow(tr("Received", "Reçue", "Mottagen"), value: event.date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                contextRow(tr("Duration", "Durée", "Varaktighet"), value: event.latency.map { "\($0) ms" } ?? tr("Not reported", "Non renseignée", "Inte angiven"))
                contextRow(tr("Event", "Événement", "Händelse"), value: event.id)
            }
        }
        .foregroundStyle(Brand.ink)
    }

    private func contextRow(_ name: String, value: String) -> some View {
        GridRow {
            Text(name)
                .foregroundStyle(Brand.muted)
            Text(value)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
        }
    }
}
