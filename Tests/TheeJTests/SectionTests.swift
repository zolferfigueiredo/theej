import Testing
@testable import TheeJ

private let sections: [PickSection<Int>] = [
    PickSection(id: "media", title: "Média", items: [("Play/pause", 0), ("Next track", 1)]),
    PickSection(id: "claude", title: "Claude", items: [("Allow or accept", 2), ("Deny request", 3)]),
]

private func hits(_ query: String) -> [String: [Int]]? {
    found(sections, query).map { Dictionary(uniqueKeysWithValues: $0.map { ($0.id, $0.items.map(\.item)) }) }
}

@Test func aSearchFindsItemsByTheirNameOrTheirSections() {
    #expect(hits("next") == ["media": [1]])
    #expect(hits("CLAUDE") == ["claude": [2, 3]])
    #expect(hits("claude deny") == ["claude": [3]])
    #expect(hits("media") == ["media": [0, 1]])
    #expect(hits("pause play") == ["media": [0]])
}

@Test func aSearchThatFindsNothingIsEmptyAndNothingTypedIsNoSearch() {
    #expect(hits("zz")?.isEmpty == true)
    #expect(hits("") == nil && hits("  /") == nil)
}
