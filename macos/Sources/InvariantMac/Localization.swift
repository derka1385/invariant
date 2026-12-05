import Foundation

/// The three languages INVARIANT ships (EN, FR, SV). `system` follows macOS and falls back to English.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, fr, sv
    var id: Self { self }

    nonisolated static let storageKey = "invariant.language"

    nonisolated static var resolved: AppLanguage {
        let stored = UserDefaults.standard.string(forKey: storageKey).flatMap(AppLanguage.init(rawValue:)) ?? .system
        if stored != .system { return stored }
        for preferred in Locale.preferredLanguages {
            switch preferred.prefix(2) {
            case "fr": return .fr
            case "sv": return .sv
            case "en": return .en
            default: continue
            }
        }
        return .en
    }

    var title: String {
        switch self {
        case .system: tr("Follow macOS", "Suivre macOS", "Följ macOS")
        case .en: "English"
        case .fr: "Français"
        case .sv: "Svenska"
        }
    }

    var locale: Locale {
        switch AppLanguage.resolved {
        case .fr: Locale(identifier: "fr_FR")
        case .sv: Locale(identifier: "sv_SE")
        default: Locale(identifier: "en_GB")
        }
    }
}

/// One string in the three shipped languages. The root view is re-identified when the language changes,
/// so every call re-reads the setting.
nonisolated func tr(_ en: String, _ fr: String, _ sv: String) -> String {
    switch AppLanguage.resolved {
    case .fr: fr
    case .sv: sv
    default: en
    }
}

/// System error texts follow the macOS language. Name the common network failures in the app's language.
nonisolated func describe(_ error: Error) -> String {
    switch (error as? URLError)?.code {
    case .cannotConnectToHost?: tr("connection refused", "connexion refusée", "anslutning nekad")
    case .timedOut?: tr("timed out", "délai dépassé", "tidsgränsen överskreds")
    case .notConnectedToInternet?: tr("no network connection", "aucune connexion réseau", "ingen nätverksanslutning")
    case .networkConnectionLost?: tr("connection lost", "connexion perdue", "anslutningen bröts")
    default: error.localizedDescription
    }
}
