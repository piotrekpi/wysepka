import Foundation

/// The app speaks Polish when the system does, and English otherwise.
enum Language {
    static let isPolish: Bool = {
        let forced = ProcessInfo.processInfo.environment["WYSEPKA_LANG"]
        return (forced ?? Locale.preferredLanguages.first ?? "en").hasPrefix("pl")
    }()

    static let locale = Locale(identifier: isPolish ? "pl_PL" : "en_US")
}

func tr(_ english: String, _ polish: String) -> String {
    Language.isPolish ? polish : english
}
