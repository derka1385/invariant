import Foundation

enum Decision: String, Decodable {
    case allow, review, block

    var title: String {
        switch self {
        case .allow: tr("Allowed", "Autorisée", "Tillåten")
        case .review: tr("Needs review", "À vérifier", "Granskas")
        case .block: tr("Blocked", "Bloquée", "Blockerad")
        }
    }

    var symbol: String {
        switch self {
        case .allow: "checkmark"
        case .review: "pause"
        case .block: "xmark"
        }
    }
}

enum ActivityFilter: String, CaseIterable, Identifiable {
    case all, review, allow, block

    var id: Self { self }

    var decision: Decision? {
        switch self {
        case .all: nil
        case .review: .review
        case .allow: .allow
        case .block: .block
        }
    }

    var title: String {
        decision?.title ?? tr("All", "Tout", "Alla")
    }

    var symbol: String {
        switch self {
        case .all: "list.bullet.rectangle"
        case .review: "tray"
        case .allow: "checkmark.circle"
        case .block: "xmark.circle"
        }
    }
}

// MARK: - What the host sends (GET …/security)

nonisolated struct Overview: Decodable {
    let admin: Bool
    let project: String
    let stopped: Bool
    let members: [Member]
    let pending: [Pending]
    let events: [Record]
    let answers: [Answer]
    let service: Service?

    struct Member: Decodable, Identifiable {
        let device: String
        let name: String
        let owner: Bool
        let suspended: Bool
        var id: String { device }
    }

    struct Pending: Decodable {
        let event: String
        let group: String?
        let expires: Double
        let member: String
        let device: String?
        let path: String
        let version: Int
        let to: String?
        let approvable: Bool
        let diff: String?
    }

    struct Record: Decodable {
        let at: Double
        let member: String
        let device: String?
        let path: String
        let base_version: Int
        let hash: String?
        let event_id: String
        let decision: Decision
        let reason: String
        let response: String?
        let outcome: String
    }

    struct Answer: Decodable {
        let action: String
        let outcome: String
        let event_id: String
    }

    struct Service: Decodable {
        let health: Health?
        let scopes: [String: [String]]?

        struct Health: Decodable {
            let ready: Bool?
            let mock: Bool?
            let mode: String?
        }
    }
}

/// The security service's own answer, as stored by the host.
nonisolated struct ServiceAnswer: Decodable {
    struct Policy: Decodable {
        let verdict: String?
        let rule_ids: [String]?
    }
    struct Detector: Decodable {
        let verdict: String?
        let model_version: String?
    }
    let policy: Policy?
    let detector: Detector?
    let latency_ms: Double?
}

// MARK: - What the views show

struct DecisionEvent: Identifiable {
    let id: String
    let path: String
    let actor: String
    let date: Date
    let decision: Decision
    let status: String
    let reason: String
    let policyVerdict: String
    let policyRule: String
    let detectorVerdict: String
    let detectorModel: String
    let latency: Int?
    /// Set while a human can still answer this review.
    let pending: Overview.Pending?
    /// How many changes are answered together (2 for a rename).
    let groupSize: Int

    var fileName: String {
        path.split(separator: "/").last.map(String.init) ?? path
    }

    /// One row per change: clients send a held change again, and each attempt is logged.
    static func list(from overview: Overview) -> [Self] {
        var seen = Set<String>()
        return overview.events.compactMap { record in
            let change = "\(record.device ?? record.member)\u{0}\(record.path)\u{0}\(record.base_version)\u{0}\(record.hash ?? "-")"
            guard seen.insert(change).inserted else { return nil }
            let waiting = overview.pending.first {
                ($0.device ?? $0.member) == (record.device ?? record.member)
                    && $0.path == record.path && $0.version == record.base_version && $0.to == record.hash
            }
            let answer = overview.answers.first { $0.event_id == record.event_id }
            let response = record.response
                .flatMap { try? JSONDecoder().decode(ServiceAnswer.self, from: Data($0.utf8)) }
            // "Needs review" only while a human can still answer; afterwards show what happened.
            let decision: Decision = if waiting != nil {
                .review
            } else if let answer {
                answer.action == "approve" && answer.outcome == "published" ? .allow : .block
            } else if record.decision == .review {
                .block
            } else {
                record.decision
            }

            let status: String = if waiting != nil {
                tr("Awaiting approval", "En attente de validation", "Väntar på godkännande")
            } else if let answer {
                if answer.action == "reject" { tr("Rejected", "Rejetée", "Avvisad") }
                else if answer.outcome == "published" { tr("Approved and published", "Approuvée et publiée", "Godkänd och publicerad") }
                else { tr("Approval refused by the host", "Validation refusée par l’hôte", "Godkännandet nekades av värden") }
            } else if record.outcome == "held" {
                record.decision == .review ? tr("The request can no longer be approved", "La demande ne peut plus être approuvée", "Begäran kan inte längre godkännas") : tr("Publication blocked", "Publication bloquée", "Publicering blockerad")
            } else {
                record.outcome == "ok" || record.outcome == "merged" ? tr("Published", "Publiée", "Publicerad") : tr("Publication not confirmed", "Publication non confirmée", "Publicering ej bekräftad")
            }

            return Self(
                id: record.event_id,
                path: record.path,
                actor: record.member,
                date: Date(timeIntervalSince1970: record.at / 1000),
                decision: decision,
                status: status,
                reason: localizedReason(record.reason, rules: response?.policy?.rule_ids),
                policyVerdict: verdictTitle(response?.policy?.verdict),
                policyRule: response?.policy?.rule_ids?.joined(separator: ", ") ?? tr("Host rule", "Règle de l’hôte", "Värdregel"),
                detectorVerdict: verdictTitle(response?.detector?.verdict),
                detectorModel: response?.detector?.model_version ?? tr("No model reported", "Aucun modèle signalé", "Ingen modell angiven"),
                latency: response?.latency_ms.map { Int($0) },
                pending: waiting,
                groupSize: waiting?.group.map { group in overview.pending.count { $0.group == group } } ?? 1
            )
        }
    }

    /// The host writes its reasons in one language. Reasons from known rules are shown in the app's language.
    static func localizedReason(_ reason: String, rules: [String]?) -> String {
        switch rules?.first {
        case "local.owner_review":
            tr("The workspace owner must check this change before it is published.", "Le responsable de l’espace doit vérifier cette modification avant publication.", "Arbetsytans ägare måste granska ändringen innan den publiceras.")
        case "local.unreviewable":
            tr("The local gate cannot check this change (conflict, binary or too large).", "Le contrôle local ne peut pas vérifier cette modification (conflit, contenu binaire ou trop volumineux).", "Den lokala grinden kan inte granska ändringen (konflikt, binärt eller för stort).")
        default: reason
        }
    }

    static func verdictTitle(_ verdict: String?) -> String {
        switch verdict {
        case "allow": tr("Allow", "Autorisation", "Tillåt")
        case "review": tr("Human review", "Revue humaine", "Mänsklig granskning")
        case "deny", "block": tr("Deny", "Refus", "Neka")
        case "safe": tr("Low risk", "Risque faible", "Låg risk")
        case "risky": tr("Risk flagged", "Risque signalé", "Risk flaggad")
        case "unknown": tr("Uncertain", "Incertaine", "Osäker")
        case "error": tr("Unavailable", "Indisponible", "Otillgänglig")
        case nil, "not_run": tr("Not run", "Non exécutée", "Ej körd")
        default: verdict ?? tr("Unknown", "Inconnu", "Okänd")
        }
    }
}
