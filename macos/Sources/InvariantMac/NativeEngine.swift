import Foundation
import Observation

struct NearbyDevice: Decodable, Identifiable {
    let id: String
    let name: String
    let device: String
    let platform: String
}

struct NearbyInvitation: Decodable, Identifiable {
    let id: String
    let from: String
    let project: String
}

struct Workspace: Decodable, Identifiable {
    let id: String
    let name: String
    let root: String
    let online: Bool
}

enum Presence: String, Decodable {
    case online, offline, unknown

    var title: String {
        switch self {
        case .online: tr("Online", "En ligne", "Online")
        case .offline: tr("Offline", "Hors ligne", "Offline")
        case .unknown: tr("Not verified", "Non vérifié", "Ej verifierat")
        }
    }
}

struct WorkspaceMember: Decodable, Identifiable {
    let id: String
    let name: String
    let presence: Presence
    let owner: Bool
    let you: Bool
    var deviceName: String?
}

struct WorkspaceFile: Decodable, Identifiable {
    let name: String
    let path: String
    let dir: Bool
    var runsCode: Bool?
    var id: String { path }
}

struct SyncEvent: Decodable, Identifiable {
    let id: String
    let memberID: String
    let actor: String
    let path: String
    let at: Double
    let decision: String
    let reason: String
    let outcome: String
    let policyVerdict: String?
    let policyRule: String?
    let detectorVerdict: String?
    let latency: Int?
    var detectorModel: String?

    var detectorAsked: Bool {
        ["safe", "risky", "unknown", "error"].contains(detectorVerdict ?? "")
    }

    var date: Date { Date(timeIntervalSince1970: at / 1000) }
    var committed: Bool { decision == "allow" && ["ok", "merged", "published"].contains(outcome) }
    var kind: Decision? { Decision(rawValue: decision) }
    var title: String {
        switch decision {
        case "allow": committed ? tr("Published by the host", "Publié par l’hôte", "Publicerad av värden") : tr("Publication not confirmed", "Publication non confirmée", "Publicering ej bekräftad")
        case "review": tr("Held for review", "Retenu pour revue", "Kvarhållen för granskning")
        case "block": tr("Blocked", "Bloqué", "Blockerad")
        default: tr("Unknown state", "État inconnu", "Okänt läge")
        }
    }
}

enum WorkspaceRequestKind: String, Decodable {
    case changes, upload, download, inventory, history

    var title: String {
        switch self {
        case .changes: tr("Checking a change", "Vérification d’une modification", "Kontroll av en ändring")
        case .upload: tr("Upload", "Envoi de contenu", "Uppladdning")
        case .download: tr("Download", "Téléchargement de contenu", "Nedladdning")
        case .inventory: tr("Index read", "Lecture de l’index", "Indexläsning")
        case .history: tr("History read", "Lecture de l’historique", "Historikläsning")
        }
    }
}

enum WorkspaceRequestTarget: String, Decodable {
    case gate, database, storage
}

struct WorkspaceRequest: Decodable, Identifiable {
    let id: String
    let memberID: String
    let actor: String
    let kind: WorkspaceRequestKind
    let target: WorkspaceRequestTarget
    let startedAt: Double
    let finishedAt: Double?
    let status: Int?

    var date: Date { Date(timeIntervalSince1970: startedAt / 1000) }
    var inProgress: Bool { finishedAt == nil }
    var duration: Int? { finishedAt.map { Int(max(0, $0 - startedAt)) } }
    var title: String { kind.title }
}

struct WorkspaceStorage: Decodable {
    let usedBytes: Int64
    let quotaBytes: Int64
}

struct WorkspaceTracking: Decodable {
    let requests: [WorkspaceRequest]
    let storage: WorkspaceStorage
    let retained: Int
}

struct WorkspaceDetails: Decodable {
    let online: Bool
    let manager: Bool
    let monitoringAvailable: Bool
    let mock: Bool
    let gate: String
    let members: [WorkspaceMember]
    let events: [SyncEvent]
    var tracking: WorkspaceTracking?
    var reviewOnly: Bool?
    var prolog: Bool?
    var detectorLocation: String?
    var unreachable: Bool?

    var detectorTitle: String {
        if mock { return tr("Simulation", "Simulation", "Simulering") }
        guard online else { return tr("State not verified", "État non vérifié", "Läge ej verifierat") }
        switch detectorLocation {
        case "local": return tr("Local adapter", "Adaptateur local", "Lokal adapter")
        case "external": return tr("External service", "Service externe", "Extern tjänst")
        case "unknown": return tr("Destination not verified", "Destination non vérifiée", "Destination ej verifierad")
        default: return tr("No service configured", "Aucun service configuré", "Ingen tjänst konfigurerad")
        }
    }

    var gateTitle: String {
        switch gate {
        case "ready":
            if mock { return tr("Simulated service", "Service simulé", "Simulerad tjänst") }
            if reviewOnly == true { return tr("Human review", "Revue humaine", "Mänsklig granskning") }
            return prolog == true ? tr("Prolog reachable", "Prolog accessible", "Prolog nåbar") : tr("Service reachable", "Service accessible", "Tjänsten nåbar")
        case "stopped": return tr("Paused", "En pause", "Pausad")
        case "unauthorized": return tr("Service access denied", "Accès au service refusé", "Åtkomst till tjänsten nekad")
        case "check": return tr("Service needs checking", "Service à vérifier", "Tjänsten behöver kontrolleras")
        default: return tr("Unavailable", "Indisponible", "Otillgänglig")
        }
    }
}

enum TransitMode: String, CaseIterable, Identifiable, Decodable {
    case live, calm, paused
    var id: Self { self }
    var title: String {
        switch self {
        case .live: tr("Live", "Direct", "Direkt")
        case .calm: tr("After edits settle", "Après les éditions", "Efter redigering")
        case .paused: tr("Paused", "En pause", "Pausad")
        }
    }
}

struct WorkspaceTransit: Decodable {
    struct Issue: Decodable {
        let path: String
        let message: String
    }

    struct Transfer: Decodable {
        let direction: String
        let paths: [String]
    }

    let mode: TransitMode
    let online: Bool
    let available: Bool
    let transfer: Transfer?
    let deletionHold: Bool
    let pending: [String]
    let conflicts: [String]
    let errors: [Issue]
    let journal: [String]
}

struct DetectorSettings: Decodable {
    let available: Bool
    let ready: Bool?
    let persistent: Bool?
    let model_version: String?
    let max_new_tokens: Int?
}

enum WorkspaceMode: String, Identifiable {
    case create, join
    var id: Self { self }
}

private struct BridgeFailure: Decodable {
    let error: String
}

private struct BridgeError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

final class NativeEngine {
    private struct Connection {
        let process: Process
        let input: Pipe
        let port: Int
        let token: String
    }

    private var connection: Connection?
    private var launchTask: Task<Connection, Error>?
    private let session = URLSession(configuration: .ephemeral)

    func request<Result: Decodable>(_ action: String, _ body: [String: String] = [:]) async throws -> Result {
        try await requestJSON(action, body)
    }

    func requestJSON<Result: Decodable, Body: Encodable>(_ action: String, _ body: Body) async throws -> Result {
        let connection = try await connect()
        var target = URLComponents()
        target.scheme = "http"
        target.host = "127.0.0.1"
        target.port = connection.port
        target.path = "/" + action
        guard let url = target.url else { throw BridgeError(tr("Invalid engine address.", "Adresse du moteur invalide.", "Ogiltig motoradress.")) }
        var request = URLRequest(url: url, timeoutInterval: 35)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + connection.token, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let failure = try? JSONDecoder().decode(BridgeFailure.self, from: data)
            if failure?.error == "Unknown action." {
                throw BridgeError(tr("This module is not served by the SyncHack engine in this build (route “\(action)”).",
                                     "Ce module n’est pas servi par le moteur SyncHack de cette version (route « \(action) »).",
                                     "Modulen tillhandahålls inte av SyncHack-motorn i den här versionen (route ”\(action)”)."))
            }
            throw BridgeError(failure?.error ?? tr("The SyncHack engine refused the request.", "Le moteur a refusé la demande.", "SyncHack-motorn nekade begäran."))
        }
        return try JSONDecoder().decode(Result.self, from: data)
    }

    private func connect() async throws -> Connection {
        if let connection, connection.process.isRunning { return connection }
        if let launchTask { return try await launchTask.value }
        let task = Task { try await self.launch() }
        launchTask = task
        defer { launchTask = nil }
        let result = try await task.value
        connection = result
        return result
    }

    private func launch() async throws -> Connection {
        let fileManager = FileManager.default
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("SyncHack")
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("synchack")
        let engine = [bundled, source].compactMap { $0 }.first {
            fileManager.fileExists(atPath: $0.appendingPathComponent("client-core/invariant-native.ts").path)
        }
        guard let engine else { throw BridgeError(tr("The SyncHack engine is missing from the app.", "Le moteur SyncHack est introuvable dans l’app.", "SyncHack-motorn saknas i appen.")) }
        guard let node = nodeExecutable() else {
            throw BridgeError(tr("Node.js 24 or later is required to start the SyncHack engine.", "Node.js 24 ou supérieur est requis pour lancer le moteur SyncHack.", "Node.js 24 eller senare krävs för SyncHack-motorn."))
        }
        let staging = fileManager.temporaryDirectory.appendingPathComponent("invariant-" + UUID().uuidString)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fileManager.removeItem(at: staging) }
        let ready = staging.appendingPathComponent("ready")
        var generator = SystemRandomNumberGenerator()
        let token = (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator)) }.joined()
        let process = Process()
        let input = Pipe()
        process.executableURL = node
        process.arguments = [engine.appendingPathComponent("client-core/invariant-native.ts").path]
        process.currentDirectoryURL = engine
        var environment = ProcessInfo.processInfo.environment
        environment.removeValue(forKey: "NODE_OPTIONS")
        environment.removeValue(forKey: "NODE_PATH")
        environment["INVARIANT_NATIVE_READY"] = ready.path
        environment["INVARIANT_NATIVE_TOKEN"] = token
        process.environment = environment
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        for _ in 0..<100 {
            if let value = try? String(contentsOf: ready, encoding: .utf8), let port = Int(value), (1...65535).contains(port) {
                return Connection(process: process, input: input, port: port, token: token)
            }
            if !process.isRunning { throw BridgeError(tr("The SyncHack engine stopped while starting. Check the Node.js version and quit any other INVARIANT instance.", "Le moteur SyncHack s’est arrêté au démarrage. Vérifie la version de Node.js et ferme toute autre instance d’INVARIANT.", "SyncHack-motorn stannade vid start. Kontrollera Node.js-versionen och avsluta andra INVARIANT-instanser.")) }
            try await Task.sleep(for: .milliseconds(100))
        }
        process.terminate()
        throw BridgeError(tr("The SyncHack engine did not answer at startup.", "Le moteur SyncHack n’a pas répondu au démarrage.", "SyncHack-motorn svarade inte vid start."))
    }

    private func nodeExecutable() -> URL? {
        let fileManager = FileManager.default
        let env = ProcessInfo.processInfo.environment
        let bundled = Bundle.main.url(forAuxiliaryExecutable: "node")?.path
        let path = (env["PATH"] ?? "").split(separator: ":").map { String($0) + "/node" }
        let nvm = fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".nvm/versions/node")
        let versions = (try? fileManager.contentsOfDirectory(at: nvm, includingPropertiesForKeys: nil)) ?? []
        func major(_ url: URL) -> Int { Int(url.lastPathComponent.dropFirst().prefix(while: \.isNumber)) ?? 0 }
        let local = versions.filter { major($0) >= 24 }.sorted { major($0) > major($1) }
            .map { $0.appendingPathComponent("bin/node").path }
        let candidates = [env["INVARIANT_NODE"], bundled].compactMap { $0 }
            + local + ["/opt/homebrew/bin/node", "/usr/local/bin/node"] + path
        return candidates.first(where: { $0.hasPrefix("/") && fileManager.isExecutableFile(atPath: $0) })
            .map { URL(fileURLWithPath: $0) }
    }
}

@Observable
final class WorkspaceModel {
    private let engine = NativeEngine()
    private(set) var spaces: [Workspace] = []
    private(set) var details: WorkspaceDetails?
    private(set) var lastLiveSnapshot: Date?
    private(set) var files: [WorkspaceFile] = []
    private(set) var folder = ""
    private(set) var demo = false
    private(set) var selected: Workspace?
    private(set) var error: String?
    private(set) var nearby: [NearbyDevice] = []
    private(set) var inbox: [NearbyInvitation] = []
    private(set) var discoveryError: String?
    private var refreshGeneration = 0
    private var folderGeneration = 0

    private struct Spaces: Decodable { let projects: [Workspace] }
    private struct Files: Decodable { let files: [WorkspaceFile] }
    private struct Joined: Decodable { let id: String }
    private struct Invite: Decodable { let invitation: String }
    private struct InviteCode: Decodable { let code: String }
    private struct Nearby: Decodable {
        let devices: [NearbyDevice]
        let invitations: [NearbyInvitation]
        let error: String?
    }
    private struct SecurityActionResult: Decodable { let ok: Bool }

    func refresh() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        do {
            let result: Spaces = try await engine.request("projects")
            guard generation == refreshGeneration else { return }
            spaces = result.projects
            if demo { return }
            if let active = selected {
                guard let updated = spaces.first(where: { $0.id == active.id }) else {
                    showSpaces()
                    return
                }
                selected = updated
                let result: WorkspaceDetails = try await engine.request("details", ["id": active.id])
                guard selected?.id == active.id, generation == refreshGeneration else { return }
                if result.unreachable == true, let previous = details, previous.manager, lastLiveSnapshot != nil {
                    details = WorkspaceDetails(
                        online: false, manager: true, monitoringAvailable: false, mock: previous.mock, gate: "unavailable",
                        members: previous.members.map {
                            WorkspaceMember(id: $0.id, name: $0.name, presence: .unknown, owner: $0.owner, you: $0.you,
                                            deviceName: $0.deviceName)
                        },
                        events: previous.events,
                        tracking: previous.tracking.map {
                            WorkspaceTracking(requests: $0.requests.filter { !$0.inProgress }, storage: $0.storage, retained: $0.retained)
                        },
                        reviewOnly: previous.reviewOnly, detectorLocation: previous.detectorLocation
                    )
                } else {
                    details = result
                    lastLiveSnapshot = result.online && result.manager ? Date() : nil
                }
            }
            error = nil
        } catch is CancellationError {
            return
        } catch {
            guard generation == refreshGeneration else { return }
            self.error = describe(error)
        }
    }

    func open(_ space: Workspace) async {
        demo = false
        selected = space
        details = nil
        lastLiveSnapshot = nil
        files = []
        folder = ""
        async let snapshot: Void = refresh()
        await openFolder("")
        await snapshot
    }

    func showSpaces() {
        refreshGeneration += 1
        folderGeneration += 1
        demo = false
        selected = nil
        details = nil
        lastLiveSnapshot = nil
        files = []
        folder = ""
        error = nil
    }

    func openDemo() {
        showSpaces()
        demo = true
        selected = Workspace(id: "demo", name: "Design Ops", root: "", online: true)
        details = .demo
        files = [
            WorkspaceFile(name: "Guides", path: "Guides", dir: true),
            WorkspaceFile(name: "Charte INVARIANT.pdf", path: "Charte INVARIANT.pdf", dir: false),
            WorkspaceFile(name: "README.md", path: "README.md", dir: false),
            WorkspaceFile(name: "package.json", path: "package.json", dir: false, runsCode: true)
        ]
    }

    func openFolder(_ path: String) async {
        guard let selected, !demo else { return }
        folderGeneration += 1
        let generation = folderGeneration
        do {
            let result: Files = try await engine.request("files", ["id": selected.id, "path": path])
            guard self.selected?.id == selected.id, folderGeneration == generation else { return }
            files = result.files
            folder = path
        } catch {
            guard self.selected?.id == selected.id, folderGeneration == generation else { return }
            self.error = describe(error)
        }
    }

    func refreshFiles() async {
        guard let selected, !demo else { return }
        let path = folder
        let generation = folderGeneration
        guard let result: Files = try? await engine.request("files", ["id": selected.id, "path": path]),
              self.selected?.id == selected.id, folderGeneration == generation, folder == path else { return }
        files = result.files
    }

    func connect(mode: WorkspaceMode, name: String, parent: URL, invitation: String, offer: String? = nil, agentDog: Bool = false) async throws {
        let response: Joined = try await engine.request(mode.rawValue, [
            "name": name, "parent": parent.path, "invitation": invitation,
            "offer": offer ?? "", "agentdog": agentDog ? "true" : "false"
        ])
        let current: Spaces = try await engine.request("projects")
        guard let workspace = current.projects.first(where: { $0.id == response.id }) else {
            throw BridgeError(tr("The workspace was created but the list could not be reloaded.", "L’espace a été créé mais sa liste n’a pas pu être rechargée.", "Arbetsytan skapades men listan kunde inte läsas om."))
        }
        await open(workspace)
        await refreshNearby()
    }

    func refreshNearby() async {
        guard !demo else { return }
        do {
            let result: Nearby = try await engine.request("nearby")
            nearby = result.devices
            inbox = result.invitations
            discoveryError = result.error
        } catch {
            nearby = []
            discoveryError = error.localizedDescription
        }
    }

    func sendInvite(to device: NearbyDevice, in space: Workspace) async throws -> String {
        let result: InviteCode = try await engine.request("invite", ["id": space.id, "peer": device.id])
        return result.code
    }

    func dismissInvitation(_ invitation: NearbyInvitation) async {
        let result: SecurityActionResult? = try? await engine.request("dismissInvitation", ["offer": invitation.id])
        if result?.ok == true { await refreshNearby() }
    }

    func invitation() async throws -> String {
        guard let selected, !demo else { throw BridgeError(tr("Choose a connected workspace.", "Choisis un espace connecté.", "Välj en ansluten arbetsyta.")) }
        let result: Invite = try await engine.request("invite", ["id": selected.id])
        return result.invitation
    }

    func transit(for id: String, mode: TransitMode? = nil, confirmed: Bool = false) async throws -> WorkspaceTransit {
        guard selected?.id == id, !demo else { throw BridgeError(tr("This workspace is no longer open.", "Cet espace n’est plus ouvert.", "Arbetsytan är inte längre öppen.")) }
        if let mode {
            return try await engine.request("transitMode", ["id": id, "mode": mode.rawValue, "confirmed": String(confirmed)])
        }
        return try await engine.request("transit", ["id": id])
    }

    func detectorSettings(for id: String, budget: Int? = nil) async throws -> DetectorSettings {
        guard selected?.id == id, !demo, details?.manager == true else {
            throw BridgeError(tr("Settings need an open workspace where you are the owner.", "Les réglages nécessitent un espace ouvert avec le rôle responsable.", "Inställningar kräver en öppen arbetsyta där du är ägare."))
        }
        if let budget {
            return try await engine.request("detectorBudget", ["id": id, "budget": String(budget)])
        }
        return try await engine.request("detectorSettings", ["id": id])
    }

    func securityOverview(for id: String) async throws -> Overview {
        guard selected?.id == id, !demo else { throw BridgeError(tr("This workspace is no longer open.", "Cet espace n’est plus ouvert.", "Arbetsytan är inte längre öppen.")) }
        return try await engine.request("workspaceSecurity", ["id": id])
    }

    func workspacePolicy(for id: String) async throws -> PolicyOverview {
        guard selected?.id == id, !demo else { throw BridgeError(tr("This workspace is no longer open.", "Cet espace n’est plus ouvert.", "Arbetsytan är inte längre öppen.")) }
        return try await engine.request("workspacePolicy", ["id": id])
    }

    func previewPolicy(_ body: PolicySubmission) async throws -> PolicyPreview {
        guard selected?.id == body.id, !demo else { throw BridgeError(tr("This workspace is no longer open.", "Cet espace n’est plus ouvert.", "Arbetsytan är inte längre öppen.")) }
        return try await engine.requestJSON("workspacePolicyPreview", body)
    }

    func activatePolicy(_ body: PolicySubmission) async throws -> PolicyOverview {
        guard selected?.id == body.id, !demo else { throw BridgeError(tr("This workspace is no longer open.", "Cet espace n’est plus ouvert.", "Arbetsytan är inte längre öppen.")) }
        return try await engine.requestJSON("workspacePolicyActivate", body)
    }

    func revokePolicy(for id: String, revision: Int) async throws -> PolicyOverview {
        guard selected?.id == id, !demo else { throw BridgeError(tr("This workspace is no longer open.", "Cet espace n’est plus ouvert.", "Arbetsytan är inte längre öppen.")) }
        return try await engine.requestJSON("workspacePolicyRevoke", PolicyRevocation(id: id, expectedRevision: revision))
    }

    /// Workspace routes added by other modules (governance agents). Throws the bridge's own error when the route is absent.
    func workspaceRequest<Result: Decodable>(_ action: String, for id: String, _ fields: [String: String] = [:]) async throws -> Result {
        guard selected?.id == id, !demo else { throw BridgeError(tr("This workspace is no longer open.", "Cet espace n’est plus ouvert.", "Arbetsytan är inte längre öppen.")) }
        var body = fields
        body["id"] = id
        return try await engine.request(action, body)
    }

    func securityAction(_ action: String, fields: [String: String], for id: String) async throws {
        guard selected?.id == id, !demo else { throw BridgeError(tr("This workspace is no longer open.", "Cet espace n’est plus ouvert.", "Arbetsytan är inte längre öppen.")) }
        let route: String
        switch action {
        case "approve": route = "workspaceApprove"
        case "reject": route = "workspaceReject"
        case "suspend": route = "workspaceSuspend"
        default: throw BridgeError(tr("Unknown security action.", "Action de sécurité inconnue.", "Okänd säkerhetsåtgärd."))
        }
        var body = fields
        body["id"] = id
        let result: SecurityActionResult = try await engine.request(route, body)
        guard result.ok else { throw BridgeError(tr("The host did not confirm the action.", "L’hôte n’a pas confirmé l’action.", "Värden bekräftade inte åtgärden.")) }
    }
}

private extension WorkspaceDetails {
    static var demo: Self {
        let members = [
            WorkspaceMember(id: "alice", name: "Alice", presence: .online, owner: true, you: true),
            WorkspaceMember(id: "bob", name: "Bob", presence: .online, owner: false, you: false),
            WorkspaceMember(id: "sven", name: "Sven", presence: .offline, owner: false, you: false)
        ]
        let now = Date().timeIntervalSince1970 * 1000
        let events = [
            SyncEvent(
                id: "demo-1048", memberID: "alice", actor: "Alice", path: "design/tokens.json", at: now - 36_000,
                decision: "allow", reason: tr("The rule allows this change.", "La règle autorise cette modification.", "Regeln tillåter ändringen."),
                outcome: "ok", policyVerdict: "allow", policyRule: "scope.write", detectorVerdict: "not_run", latency: 118
            ),
            SyncEvent(
                id: "demo-1047", memberID: "bob", actor: "Bob", path: "config/storage.yml", at: now - 156_000,
                decision: "review", reason: tr("Protected configuration waits for human review.", "La configuration protégée attend une revue humaine.", "Skyddad konfiguration väntar på mänsklig granskning."),
                outcome: "held", policyVerdict: "review", policyRule: "protected.review", detectorVerdict: "not_run", latency: 17
            ),
            SyncEvent(
                id: "demo-1046", memberID: "sven", actor: "Sven", path: "admin/access.json", at: now - 462_000,
                decision: "block", reason: tr("The path is outside the member’s write scope.", "Le chemin est en dehors du périmètre d’écriture du membre.", "Sökvägen ligger utanför medlemmens skrivbehörighet."),
                outcome: "held", policyVerdict: "deny", policyRule: "scope.write", detectorVerdict: "not_run", latency: 9
            )
        ]
        let tracking = WorkspaceTracking(
            requests: [
                WorkspaceRequest(id: "demo-request-3", memberID: "bob", actor: "Bob", kind: .history, target: .database,
                                 startedAt: now - 8_000, finishedAt: now - 7_880, status: 200),
                WorkspaceRequest(id: "demo-request-2", memberID: "alice", actor: "Alice", kind: .changes, target: .gate,
                                 startedAt: now - 36_182, finishedAt: now - 36_000, status: 200),
                WorkspaceRequest(id: "demo-request-1", memberID: "alice", actor: "Alice", kind: .upload, target: .storage,
                                 startedAt: now - 42_000, finishedAt: now - 41_600, status: 204)
            ],
            storage: WorkspaceStorage(usedBytes: 146_800_640, quotaBytes: 5_368_709_120),
            retained: 120
        )
        return Self(online: true, manager: true, monitoringAvailable: true, mock: true, gate: "ready", members: members, events: events, tracking: tracking)
    }
}
