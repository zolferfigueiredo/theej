import Foundation

let foldedSections = "foldedSections"  // the ids of the folded ones, in the defaults

// A section of the list of what a control can do. id is what a folded one is saved by.
struct PickSection<Item> {
    let id: String
    let title: String
    var items: [(title: String, item: Item)]
}

private func plain(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
}

// What a search leaves of sections, or nil with nothing typed. A section's own name finds all of it.
func found<Item>(_ sections: [PickSection<Item>], _ query: String) -> [PickSection<Item>]? {
    let words = plain(query).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    guard !words.isEmpty else { return nil }
    return sections.compactMap { section in
        let items = section.items.filter { item in
            let text = plain("\(section.title) \(item.title)")
            return words.allSatisfy { text.contains($0) }
        }
        return items.isEmpty ? nil : PickSection(id: section.id, title: section.title, items: items)
    }
}
