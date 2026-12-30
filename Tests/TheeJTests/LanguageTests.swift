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

// A control's jobs are told apart by their names alone.
@Test func jobNamesStayApartInEveryLanguage() {
    for language in Language.allCases {
        let names = Strings.en.keys.filter { $0.hasPrefix("job.") && !["job.empty", "job.nothing"].contains($0) }.map { tr($0, ["n": 1], in: language) }
        #expect(Set(names).count == names.count, "\(language.rawValue): \(names)")
    }
}

@Test func aNumberTakesItsLanguagesForm() {
    let words = { (n: Int, language: Language) in plural("notice.calibrate", n, in: language) }
    #expect(words(1, .en) != words(2, .en).replacingOccurrences(of: "2", with: "1"))
    #expect(words(2, .pl) != words(5, .pl).replacingOccurrences(of: "5", with: "2") && words(22, .pl) == words(2, .pl).replacingOccurrences(of: "2", with: "22"))
    #expect(words(21, .ru) == words(1, .ru).replacingOccurrences(of: "1", with: "21") && words(11, .uk) == words(5, .uk).replacingOccurrences(of: "5", with: "11"))
}

@Test func everyLanguageHasANameAndAFlag() {
    #expect(Language.allCases.count == 12)
    #expect(Set(Language.allCases.map(\.name)).count == 12 && Set(Language.allCases.map(\.flag)).count == 12)
    #expect(Language.pt.flag == "🇧🇷")
}
