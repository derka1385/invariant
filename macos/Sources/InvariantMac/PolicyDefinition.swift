import Foundation

enum PolicyOperation: String, CaseIterable, Codable, Identifiable {
    case create, modify, delete
    var id: Self { self }

    var title: String {
        switch self {
        case .create: tr("Create", "Créer", "Skapa")
        case .modify: tr("Modify", "Modifier", "Ändra")
        case .delete: tr("Delete", "Supprimer", "Ta bort")
        }
    }
}

enum PolicyEffect: String, CaseIterable, Codable, Identifiable {
    case allow, review, deny
    var id: Self { self }

    var title: String {
        switch self {
        case .allow: tr("Allow", "Autoriser", "Tillåt")
        case .review: tr("Require approval", "Exiger une approbation", "Kräv godkännande")
        case .deny: tr("Forbid", "Interdire", "Förbjud")
        }
    }
}

enum PolicyScope: String, CaseIterable, Codable, Identifiable {
    case file, directory, workspace
    var id: Self { self }

    var title: String {
        switch self {
        case .file: tr("Exact file", "Fichier exact", "Exakt fil")
        case .directory: tr("Folder and contents", "Dossier et contenu", "Mapp och innehåll")
        case .workspace: tr("Whole workspace", "Tout l’espace", "Hela arbetsytan")
        }
    }
}

enum PolicySubject: String, CaseIterable, Codable, Identifiable {
    case member, team
    var id: Self { self }
    var title: String { self == .member ? tr("Member", "Membre", "Medlem") : tr("Team", "Équipe", "Team") }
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
        case .unconfigured: tr("Existing control", "Contrôle existant", "Befintlig kontroll")
        case .active: tr("Active policy", "Politique active", "Aktiv policy")
        case .revoked: tr("Publication blocked", "Publication bloquée", "Publicering blockerad")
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
            case "allow": tr("Allowed by this policy", "Autorisation par cette politique", "Tillåts av policyn")
            case "review_required": tr("Approval required", "Approbation requise", "Godkännande krävs")
            default: tr("Publication forbidden", "Publication interdite", "Publicering förbjuden")
            }
        }
    }

    let revision: Int
    let ticket: String
    let digest: String
    let facts: String
    let example: Result?
}
