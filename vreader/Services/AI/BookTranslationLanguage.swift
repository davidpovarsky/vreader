// Purpose: the language a whole book is translated into. The book's bilingual-reading choice
// when the user made one, otherwise the app's own language. Keys are English language names,
// as the bilingual cache and the translation prompt use them.

import Foundation

enum BookTranslationLanguage {
    /// `chosen` is the book's saved bilingual language, nil when never chosen.
    static func target(chosen: String?, preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        if let chosen, !chosen.isEmpty { return chosen }
        return appLanguage(preferredLanguages) ?? BilingualReadingViewModel.defaultTargetLanguage
    }

    /// The bilingual languages, with `current` added when it is not one of them.
    static func options(including current: String) -> [String] {
        let keys = BilingualLanguage.all.map(\.key)
        return keys.contains(current) ? keys : [current] + keys
    }

    /// The name shown to the user, in the app's language.
    static func displayName(forKey key: String, locale: Locale = .current) -> String {
        if BilingualLanguage.find(key: key) != nil { return BilingualLanguage.displayName(forKey: key) }
        let english = Locale(identifier: "en")
        let code = Locale.LanguageCode.isoLanguageCodes.first {
            english.localizedString(forLanguageCode: $0.identifier) == key
        }
        return code.flatMap { locale.localizedString(forLanguageCode: $0.identifier) } ?? key
    }

    static func appLanguage(_ preferredLanguages: [String]) -> String? {
        guard let code = preferredLanguages.first.map({ Locale.Language(identifier: $0) })?.languageCode?.identifier else {
            return nil
        }
        return Locale(identifier: "en").localizedString(forLanguageCode: code)
    }
}
