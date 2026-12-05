import SwiftUI

struct WorkspaceOverview: View {
    let details: WorkspaceDetails
    let isDemo: Bool
    let snapshotDate: Date?
    let showTransfers: () -> Void
    let showActivity: () -> Void

    @State private var memberID: String?
    @State private var page = 0

    private var selectedMember: WorkspaceMember? { details.members.first { $0.id == memberID } }

    private var trace: ManagerTrace? {
        let events = details.events.filter { memberID == nil || $0.memberID == memberID }
        if let latest = events.first { return .decision(latest) }
        return details.tracking?.requests.first { memberID == nil || $0.memberID == memberID }.map(ManagerTrace.request)
    }

    private var onlineCount: Int { details.members.count { $0.presence == .online } }
    private var pageCount: Int { max(1, (details.members.count + 5) / 6) }
    private var currentPage: Int { min(page, pageCount - 1) }
    private var visibleMembers: [WorkspaceMember] {
        Array(details.members.dropFirst(currentPage * 6).prefix(6))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Qui est connecté et où vont les fichiers ?")
                        .font(.title2.weight(.medium)).accessibilityAddTraits(.isHeader)
                    Text("Sélectionne un appareil pour suivre sa dernière activité.")
                        .font(.callout).foregroundStyle(Brand.muted)
                }
                Spacer()
                Button("Voir mes transferts", systemImage: "arrow.left.arrow.right", action: showTransfers)
                    .buttonStyle(.bordered)
            }
            .reveal(1)

            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 18) {
                    Label(presence, systemImage: "desktopcomputer")
                    Spacer()
                    if isDemo {
                        Label("Démonstration", systemImage: "eye")
                    } else if !details.online, let snapshotDate {
                        Label("Relevé de \(snapshotDate.formatted(.dateTime.hour().minute()))", systemImage: "clock")
                    } else {
                        Label(details.gateTitle, systemImage: "checkmark.shield")
                    }
                }
                .font(.callout.weight(.medium))
                .foregroundStyle(Brand.muted)
                .padding(16)

                Divider()
                ManagerTopology(
                    details: details, members: visibleMembers, trace: trace, selectedMember: memberID,
                    animatesNewRequests: false
                ) { id in
                    memberID = memberID == id ? nil : id
                }
                Divider()

                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        if let trace {
                            Text(trace.routeDescription).font(.callout.weight(.medium))
                            Text(trace.label).font(.caption).foregroundStyle(Brand.muted).lineLimit(1).truncationMode(.middle)
                        } else {
                            Text(selectedMember.map { "Activité de \($0.name)" } ?? "Activité de l’espace")
                                .font(.callout.weight(.medium))
                            Text("Les requêtes et décisions apparaissent ici après leur traitement.")
                                .font(.caption).foregroundStyle(Brand.muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .id(trace?.label ?? memberID ?? "space")
                    .transition(.opacity.combined(with: .offset(x: 6)))
                    .animation(.smooth(duration: 0.3), value: memberID)
                    Spacer()
                    if pageCount > 1 {
                        Button("Appareils précédents", systemImage: "chevron.left") {
                            page = currentPage - 1
                            memberID = nil
                        }
                        .labelStyle(.iconOnly)
                        .controlSize(.small)
                        .disabled(currentPage == 0)
                        Text("\(currentPage + 1) / \(pageCount)").font(.caption.monospacedDigit())
                        Button("Appareils suivants", systemImage: "chevron.right") {
                            page = currentPage + 1
                            memberID = nil
                        }
                        .labelStyle(.iconOnly)
                        .controlSize(.small)
                        .disabled(currentPage + 1 == pageCount)
                    }
                    if details.manager {
                        Button("Journal réseau", systemImage: "arrow.up.right", action: showActivity)
                            .buttonStyle(.plain)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(Brand.accent)
                    }
                }
                .padding(16)
            }
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 16))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Brand.rule).allowsHitTesting(false) }
            .reveal(2)

            if let event = details.events.first(where: { $0.detectorAsked }),
               details.detectorLocation == "local" || details.detectorLocation == "external" || isDemo {
                Label(detectorCaption(event), systemImage: "arrow.up.right.square")
                    .font(.callout).foregroundStyle(Brand.muted)
                    .textSelection(.enabled)
            }
        }
        .onChange(of: details.members.map(\.id)) { _, members in
            if let memberID, !members.contains(memberID) { self.memberID = nil }
        }
    }

    private var presence: String {
        guard details.online else { return "Présence non vérifiée" }
        return onlineCount == 1 ? "1 appareil connecté" : "\(onlineCount) appareils connectés"
    }

    private func detectorCaption(_ event: SyncEvent) -> String {
        let model = event.detectorModel ?? (isDemo ? "Détecteur simulé" : "Modèle non renseigné")
        if event.detectorVerdict == "error" {
            return "Dernière demande IA dans ce relevé · Réponse indisponible"
        }
        return "Dernière réponse IA dans ce relevé · \(model) · \(event.date.formatted(.dateTime.hour().minute()))"
    }
}
