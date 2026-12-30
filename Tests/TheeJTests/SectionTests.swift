import Testing
@testable import TheeJ

private let sections: [PickSection<Int>] = [
    PickSection(title: "Média", items: [("Play/pause", 0), ("Next track", 1)]),
    PickSection(title: "Claude", items: [("Allow or accept", 2), ("Deny request", 3)]),
]

private func hits(_ query: String) -> [String: [Int]]? {
    found(sections, query).map { Dictionary(uniqueKeysWithValues: $0.map { ($0.title, $0.items.map(\.item)) }) }
}

@Test func aSearchFindsItemsByTheirNameOrTheirSections() {
    #expect(hits("next") == ["Média": [1]])
    #expect(hits("CLAUDE") == ["Claude": [2, 3]])
    #expect(hits("claude deny") == ["Claude": [3]])
    #expect(hits("media") == ["Média": [0, 1]])
    #expect(hits("pause play") == ["Média": [0]])
}

@Test func aSearchThatFindsNothingIsEmptyAndNothingTypedIsNoSearch() {
    #expect(hits("zz")?.isEmpty == true)
    #expect(hits("") == nil && hits("  /") == nil)
}
