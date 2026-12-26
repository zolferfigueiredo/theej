import Foundation
import Testing
@testable import TheeJ

/// "knobs_found.one" and "knobs_found.few" are forms of "knobs_found".
private func base(_ key: String) -> String {
    let parts = key.split(separator: ".")
    return ["one", "few", "many", "other"].contains(String(parts.last ?? "")) ? parts.dropLast().joined(separator: ".") : key
}

private func placeholders(_ text: String) -> Set<String> {
    Set(text.matches(of: #/\{[a-z]+\}/#).map { String($0.output) })
}

@Test func everyLanguageHasEveryString() {
    let english = Set(Strings.en.keys.map(base))
    for language in Language.allCases {
        let keys = Set((Strings.all[language] ?? [:]).keys.map(base))
        #expect(keys == english, "\(language.rawValue): \(keys.symmetricDifference(english).sorted())")
    }
}

// A translation that drops or misspells {letter} would show the braces, or lose the knob.
@Test func everyTranslationKeepsItsPlaceholders() {
    for language in Language.allCases {
        for (key, text) in Strings.all[language] ?? [:] {
            let english = Strings.en[key] ?? Strings.en[base(key) + ".other"] ?? ""
            #expect(placeholders(text) == placeholders(english), "\(language.rawValue) \(key): \(text)")
        }
    }
}

// A knob's popup lists its jobs under section headers by their short names, which must still tell them apart.
@Test func jobNamesStayApartInEveryLanguage() {
    for language in Language.allCases {
        let short = ["short.builtin_display", "short.screen", "short.warmth", "short.builtin", "short.external"]
        let names =
            short.map { tr($0, ["n": 1], in: language) }
            + ["job.master", "job.microphone", "job.system_sounds"].map { tr($0, in: language) }
        #expect(Set(names).count == names.count, "\(language.rawValue): \(names)")
    }
}

@Test func everyLanguageHasANameAndAFlag() {
    #expect(Language.allCases.count == 12)
    #expect(Set(Language.allCases.map(\.name)).count == 12 && Set(Language.allCases.map(\.flag)).count == 12)
    #expect(Language.pt.flag == "🇧🇷")
}
