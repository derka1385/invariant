import Foundation

enum PolicyOperation: String, CaseIterable, Codable, Identifiable {
    case create, modify, delete
    var id: Self { self }

    var title: String {
        switch self {
        case .create: "Créer"
        case .modify: "Modifier"
        case .delete: "Supprimer"
        }
    }
}

enum PolicyEffect: String, CaseIterable, Codable, Identifiable {
    case allow, review, deny
    var id: Self { self }

    var title: String {
        switch self {
        case .allow: "Autoriser"
        case .review: "Exiger une approbation"
        case .deny: "Interdire"
        }
    }
}

enum PolicyScope: String, CaseIterable, Codable, Identifiable {
    case file, directory, workspace
    var id: Self { self }

    var title: String {
        switch self {
        case .file: "Fichier exact"
        case .directory: "Dossier et contenu"
        case .workspace: "Tout l’espace"
        }
    }
}

enum PolicySubject: String, CaseIterable, Codable, Identifiable {
    case member, team
    var id: Self { self }
    var title: String { self == .member ? "Membre" : "Équipe" }
}

struct PolicyTeam: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name = ""
    var members: [String] = []
}

struct PolicyRule: Codable, Equatable, Identifiable {
    var id = UUID()
    var subject: PolicySubject = .member
    var subjectId = ""
    var kind: PolicyScope = .directory
    var path = ""
    var operations: [PolicyOperation] = [.create, .modify]
    var effect: PolicyEffect = .allow

    private enum CodingKeys: String, CodingKey {
        case subject, subjectId, kind, path, operations, effect
    }
}

struct PolicyProtection: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: PolicyScope = .file
    var path = ""
    var effect: PolicyEffect = .review

    private enum CodingKeys: String, CodingKey { case kind, path, effect }
}

struct PolicyDefinition: Codable, Equatable {
    var teams: [PolicyTeam] = []
    var rules: [PolicyRule] = []
    var protections: [PolicyProtection] = []
}

struct PolicyMember: Decodable, Identifiable {
    let id: String
    let name: String
}

enum PolicyStatus: String, Decodable {
    case unconfigured, active, revoked

    var title: String {
        switch self {
        case .unconfigured: "Contrôle existant"
        case .active: "Politique active"
        case .revoked: "Publication bloquée"
        }
    }
}

struct PolicyRevision: Decodable, Identifiable {
    let revision: Int
    let status: PolicyStatus
    let author: String
    let at: Double
    let digest: String
    var id: Int { revision }
    var date: Date { Date(timeIntervalSince1970: at / 1000) }
}

struct PolicyOverview: Decodable {
    let workspace: String
    let members: [PolicyMember]
    let revision: Int
    let status: PolicyStatus
    let definition: PolicyDefinition
    let history: [PolicyRevision]
}

struct PolicyExample: Encodable {
    var member = ""
    var operation: PolicyOperation = .create
    var path = ""
}

struct PolicySubmission: Encodable {
    let id: String
    let expectedRevision: Int
    let definition: PolicyDefinition
    var example: PolicyExample?
    var ticket: String?
}

struct PolicyRevocation: Encodable {
    let id: String
    let expectedRevision: Int
}

struct PolicyPreview: Decodable {
    struct Result: Decodable {
        let decision: String
        let reasons: [String]

        var title: String {
            switch decision {
            case "allow": "Autorisation par cette politique"
            case "review_required": "Approbation requise"
            default: "Publication interdite"
            }
        }
    }

    let revision: Int
    let ticket: String
    let digest: String
    let facts: String
    let example: Result?
}
