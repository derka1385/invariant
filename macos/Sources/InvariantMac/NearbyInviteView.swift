import SwiftUI

struct NearbyInviteView: View {
    let model: WorkspaceModel
    let space: Workspace

    @Environment(\.dismiss) private var dismiss
    @State private var sending: String?
    @State private var codes: [String: String] = [:]
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(tr("Invite to \(space.name)", "Inviter dans \(space.name)", "Bjud in till \(space.name)")).font(.title2.weight(.medium))
            Text(tr("Devices running INVARIANT on this network appear here.", "Les appareils qui exécutent INVARIANT sur ce réseau apparaissent ici.", "Enheter som kör INVARIANT på det här nätverket visas här."))
                .foregroundStyle(Brand.muted)
            if let problem = model.discoveryError {
                Text(problem).foregroundStyle(Brand.muted)
            } else if model.nearby.isEmpty {
                Text(tr("No devices discovered yet.", "Aucun appareil détecté pour l’instant.", "Inga enheter hittade ännu.")).foregroundStyle(Brand.muted)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.nearby) { peer in
                            HStack(spacing: 12) {
                                Image(systemName: peer.platform == "macOS" ? "laptopcomputer" : "desktopcomputer")
                                    .foregroundStyle(Brand.muted)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(peer.name).fontWeight(.medium)
                                    Text("\(peer.device) · \(peer.platform)").font(.caption).foregroundStyle(Brand.muted)
                                }
                                Spacer()
                                if let code = codes[peer.id] {
                                    VStack(alignment: .trailing, spacing: 4) {
                                        Text(tr("Code to share", "Code à transmettre", "Kod att dela")).font(.caption).foregroundStyle(Brand.muted)
                                        Text(code).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                                    }
                                } else {
                                    Button(sending == peer.id ? tr("Sending…", "Envoi…", "Skickar…") : tr("Invite", "Inviter", "Bjud in")) { invite(peer) }
                                        .disabled(sending != nil)
                                }
                            }
                            .padding(.vertical, 10)
                            Divider()
                        }
                    }
                }
                .frame(maxHeight: 270)
            }
            if let error { Text(error).foregroundStyle(Brand.status(.block).foreground) }
            HStack {
                Spacer()
                Button(tr("Close", "Fermer", "Stäng")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .background(Brand.surface)
        .foregroundStyle(Brand.ink)
        .task { await model.refreshNearby() }
    }

    private func invite(_ peer: NearbyDevice) {
        sending = peer.id
        error = nil
        Task {
            defer { sending = nil }
            do { codes[peer.id] = try await model.sendInvite(to: peer, in: space) }
            catch { self.error = error.localizedDescription }
        }
    }
}
