import Foundation
import Observation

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
        case .online: "En ligne"
        case .offline: "Hors ligne"
        case .unknown: "Non vérifié"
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
        case "allow": committed ? "Publié par l’hôte" : "Publication non confirmée"
        case "review": "Retenu pour revue"
        case "block": "Bloqué"
        default: "État inconnu"
        }
    }
}

enum WorkspaceRequestKind: String, Decodable {
    case changes, upload, download, inventory, history

    var title: String {
        switch self {
        case .changes: "Vérification d’une modification"
        case .upload: "Envoi de contenu"
        case .download: "Téléchargement de contenu"
        case .inventory: "Lecture de l’index"
        case .history: "Lecture de l’historique"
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
        if mock { return "Simulation" }
        guard online else { return "État non vérifié" }
        switch detectorLocation {
        case "local": return "Adaptateur local"
        case "external": return "Service externe"
        case "unknown": return "Destination non vérifiée"
        default: return "Aucun service configuré"
        }
    }

    var gateTitle: String {
        switch gate {
        case "ready":
            if mock { return "Service simulé" }
            if reviewOnly == true { return "Revue humaine" }
            return prolog == true ? "Prolog accessible" : "Service accessible"
        case "stopped": return "En pause"
        case "unauthorized": return "Accès au service refusé"
        case "check": return "Service à vérifier"
        default: return "Indisponible"
        }
    }
}

enum TransitMode: String, CaseIterable, Identifiable, Decodable {
    case live, calm, paused
    var id: Self { self }
    var title: String {
        switch self {
        case .live: "Direct"
        case .calm: "Après les éditions"
        case .paused: "En pause"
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
        guard let url = target.url else { throw BridgeError("Adresse du moteur invalide.") }
        var request = URLRequest(url: url, timeoutInterval: 35)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + connection.token, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let failure = try? JSONDecoder().decode(BridgeFailure.self, from: data)
            throw BridgeError(failure?.error ?? "Le moteur a refusé la demande.")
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
        guard let engine else { throw BridgeError("Le moteur SyncHack est introuvable dans l’app.") }
        guard let node = nodeExecutable() else {
            throw BridgeError("Node.js 24 ou supérieur est requis pour lancer le moteur SyncHack.")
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
            if !process.isRunning { throw BridgeError("Le moteur SyncHack s’est arrêté au démarrage. Vérifie la version de Node.js et ferme toute autre instance d’INVARIANT.") }
            try await Task.sleep(for: .milliseconds(100))
        }
        process.terminate()
        throw BridgeError("Le moteur SyncHack n’a pas répondu au démarrage.")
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
    private var refreshGeneration = 0
    private var folderGeneration = 0

    private struct Spaces: Decodable { let projects: [Workspace] }
    private struct Files: Decodable { let files: [WorkspaceFile] }
    private struct Joined: Decodable { let id: String }
    private struct Invite: Decodable { let invitation: String }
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
            self.error = error.localizedDescription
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
            self.error = error.localizedDescription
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

    func connect(mode: WorkspaceMode, name: String, parent: URL, invitation: String) async throws {
        let response: Joined = try await engine.request(mode.rawValue, [
            "name": name, "parent": parent.path, "invitation": invitation
        ])
        let current: Spaces = try await engine.request("projects")
        guard let workspace = current.projects.first(where: { $0.id == response.id }) else {
            throw BridgeError("L’espace a été créé mais sa liste n’a pas pu être rechargée.")
        }
        await open(workspace)
    }

    func invitation() async throws -> String {
        guard let selected, !demo else { throw BridgeError("Choisis un espace connecté.") }
        let result: Invite = try await engine.request("invite", ["id": selected.id])
        return result.invitation
    }

    func transit(for id: String, mode: TransitMode? = nil, confirmed: Bool = false) async throws -> WorkspaceTransit {
        guard selected?.id == id, !demo else { throw BridgeError("Cet espace n’est plus ouvert.") }
        if let mode {
            return try await engine.request("transitMode", ["id": id, "mode": mode.rawValue, "confirmed": String(confirmed)])
        }
        return try await engine.request("transit", ["id": id])
    }

    func detectorSettings(for id: String, budget: Int? = nil) async throws -> DetectorSettings {
        guard selected?.id == id, !demo, details?.manager == true else {
            throw BridgeError("Les réglages nécessitent un espace ouvert avec le rôle responsable.")
        }
        if let budget {
            return try await engine.request("detectorBudget", ["id": id, "budget": String(budget)])
        }
        return try await engine.request("detectorSettings", ["id": id])
    }

    func securityOverview(for id: String) async throws -> Overview {
        guard selected?.id == id, !demo else { throw BridgeError("Cet espace n’est plus ouvert.") }
        return try await engine.request("workspaceSecurity", ["id": id])
    }

    func workspacePolicy(for id: String) async throws -> PolicyOverview {
        guard selected?.id == id, !demo else { throw BridgeError("Cet espace n’est plus ouvert.") }
        return try await engine.request("workspacePolicy", ["id": id])
    }

    func previewPolicy(_ body: PolicySubmission) async throws -> PolicyPreview {
        guard selected?.id == body.id, !demo else { throw BridgeError("Cet espace n’est plus ouvert.") }
        return try await engine.requestJSON("workspacePolicyPreview", body)
    }

    func activatePolicy(_ body: PolicySubmission) async throws -> PolicyOverview {
        guard selected?.id == body.id, !demo else { throw BridgeError("Cet espace n’est plus ouvert.") }
        return try await engine.requestJSON("workspacePolicyActivate", body)
    }

    func revokePolicy(for id: String, revision: Int) async throws -> PolicyOverview {
        guard selected?.id == id, !demo else { throw BridgeError("Cet espace n’est plus ouvert.") }
        return try await engine.requestJSON("workspacePolicyRevoke", PolicyRevocation(id: id, expectedRevision: revision))
    }

    func securityAction(_ action: String, fields: [String: String], for id: String) async throws {
        guard selected?.id == id, !demo else { throw BridgeError("Cet espace n’est plus ouvert.") }
        let route: String
        switch action {
        case "approve": route = "workspaceApprove"
        case "reject": route = "workspaceReject"
        case "suspend": route = "workspaceSuspend"
        default: throw BridgeError("Action de sécurité inconnue.")
        }
        var body = fields
        body["id"] = id
        let result: SecurityActionResult = try await engine.request(route, body)
        guard result.ok else { throw BridgeError("L’hôte n’a pas confirmé l’action.") }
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
                decision: "allow", reason: "La règle autorise cette modification.",
                outcome: "ok", policyVerdict: "allow", policyRule: "scope.write", detectorVerdict: "not_run", latency: 118
            ),
            SyncEvent(
                id: "demo-1047", memberID: "bob", actor: "Bob", path: "config/storage.yml", at: now - 156_000,
                decision: "review", reason: "La configuration protégée attend une revue humaine.",
                outcome: "held", policyVerdict: "review", policyRule: "protected.review", detectorVerdict: "not_run", latency: 17
            ),
            SyncEvent(
                id: "demo-1046", memberID: "sven", actor: "Sven", path: "admin/access.json", at: now - 462_000,
                decision: "block", reason: "Le chemin est en dehors du périmètre d’écriture du membre.",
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
