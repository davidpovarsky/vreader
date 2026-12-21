// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu-reader cba03375, Modules/Services/Works/HomeSectionEditor.swift.
// Host changes: no book-source categories and no libraries to leave out of the newest books.
import Foundation

/// One section's form, for a new section and for one already on the home.
///
/// - A new section is kept here until Add: a form left with Cancel changes nothing. It has no
///   binding until the content picker gives it one.
/// - A section already on the home is written back on every change, in its place.
@MainActor
final class HomeSectionEditor: ObservableObject {
    /// The section as the form shows it.
    struct Draft: Equatable {
        var id: UUID
        var layout: HomeSectionLayout
        /// Empty reads the binding's own.
        var title: String
        /// Empty reads the binding's own, if it has one.
        var subtitle: String
        var binding: HomeSectionBinding?
        var isEnabled: Bool
        var parameters: [String: String]

        var section: HomeSection? {
            binding.map {
                HomeSection(id: id, layout: layout, title: title, subtitle: subtitle, binding: $0, isEnabled: isEnabled,
                            parameters: parameters)
            }
        }
    }

    @Published private(set) var draft: Draft
    /// Not yet on the home.
    let isNew: Bool
    private let store: HomePageStore

    /// A new section: `layout` is chosen first.
    init(newSectionIn store: HomePageStore = .shared, layout: HomeSectionLayout) {
        draft = Draft(id: UUID(), layout: layout, title: "", subtitle: "", binding: nil, isEnabled: true, parameters: [:])
        isNew = true
        self.store = store
    }

    init(section: HomeSection, store: HomePageStore = .shared) {
        draft = Draft(id: section.id, layout: section.layout, title: section.title, subtitle: section.subtitle,
                      binding: section.binding, isEnabled: section.isEnabled, parameters: section.parameters)
        isNew = false
        self.store = store
    }

    /// What the preview draws: the section, shown, whatever its switch says.
    var previewSection: HomeSection? {
        guard var section = draft.section else { return nil }
        section.isEnabled = true
        return section
    }

    // MARK: Changing

    func setLayout(_ layout: HomeSectionLayout) { change { $0.layout = layout } }
    func setTitle(_ title: String) { change { $0.title = title } }
    func setSubtitle(_ subtitle: String) { change { $0.subtitle = subtitle } }
    func setEnabled(_ isEnabled: Bool) { change { $0.isEnabled = isEnabled } }

    /// The content picker's choice, with the parameters that go with it; those of the binding it
    /// replaces go.
    /// - Parameter itemTitle: the choice's name, for a binding that cannot name itself (a feed): it
    ///   becomes the title. A binding that names itself leaves the title empty, to follow it. Either
    ///   way the title the section had goes, the reader's too: it named what it showed before.
    func choose(_ binding: HomeSectionBinding, parameters: [String: String] = [:], itemTitle: String = "") {
        let ownName = HomeSection(layout: draft.layout, binding: binding, parameters: parameters).displayTitle
        change {
            $0.binding = binding
            $0.parameters = parameters
            $0.title = ownName.isEmpty ? itemTitle : ""
            // What is lists alone is drawn only by the layouts of lists.
            if !HomeLayoutStyle.choices(for: binding).contains($0.layout.style) { $0.layout = .collection }
        }
    }

    /// A parameter of the section's one list; nil goes back to its default.
    func setParameter(_ name: String, to value: String?) { change { $0.parameters[name] = value } }

    // MARK: A section of lists

    /// The cards the section draws in a layout of lists, in this order.
    var listCards: [HomeListCard] { draft.section?.listCards ?? [] }

    var canAddCard: Bool { listCards.count < HomeSection.listCardLimit }

    /// `cards` after the ones there, each once, up to the limit. The place of the first of them
    /// among the cards, there already or added; nil when none of them is (the section is full).
    @discardableResult
    func addCards(_ cards: [HomeListCard]) -> Int? {
        var kept = listCards
        // Once by its list, whatever the card there is named: the photo is the list's.
        for card in cards where kept.count < HomeSection.listCardLimit && !kept.contains(where: card.showsSameList) {
            kept.append(card)
        }
        setCards(kept)
        return cards.first.flatMap { added in listCards.firstIndex(where: added.showsSameList) }
    }

    /// The last card stays: without it the section would show nothing.
    func removeCard(at index: Int) {
        var cards = listCards
        guard cards.count > 1, cards.indices.contains(index) else { return }
        cards.remove(at: index)
        setCards(cards)
    }

    /// A card's own parameter; nil goes back to its list's default.
    func setCardParameter(at index: Int, _ name: String, to value: String?) {
        var cards = listCards
        guard cards.indices.contains(index) else { return }
        cards[index].parameters[name] = value
        guard !cards.enumerated().contains(where: { $0.offset != index && cards[index].showsSameList(as: $0.element) }) else { return }
        moveCardPhoto(from: listCards[index], to: cards[index])
        setCards(cards)
    }

    /// A card's own name, in place of its list's; empty goes back to the list's. A list with no
    /// name of its own (a feed) keeps the one it has rather than none.
    func setCardTitle(at index: Int, to title: String) {
        var cards = listCards
        guard cards.indices.contains(index) else { return }
        // As it is typed: trimmed at every key, the field lost the space between two words.
        let isBlank = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard !isBlank || cards[index].binding.namesItsList else { return }
        cards[index].title = isBlank ? "" : title
        setCards(cards)
    }

    /// Another list in a card's place.
    func replaceCard(at index: Int, with card: HomeListCard) {
        var cards = listCards
        guard cards.indices.contains(index),
              !cards.enumerated().contains(where: { $0.offset != index && card.showsSameList(as: $0.element) }) else { return }
        cards[index] = card
        moveCardPhoto(from: listCards[index], to: card)
        setCards(cards)
    }

    /// The banner cards' photos, the home's.
    var cardPhotos: HomeListCardPhotos { store.cardPhotos }

    /// The photo `card` has in this section.
    func photoID(of card: HomeListCard) -> HomeListCardPhotoID? {
        HomeListCardPhotoID(section: draft.id, binding: card.binding, parameters: card.parameters)
    }

    private func moveCardPhoto(from old: HomeListCard, to new: HomeListCard) {
        guard let from = photoID(of: old), let to = photoID(of: new) else { return }
        store.cardPhotos.movePhoto(from: from, to: to)
    }

    /// The cards written as the section (`HomeSection.settingCards`), and after them those the
    /// form does not show, kept as they were: a later build's lists, and any past the limit.
    private func setCards(_ cards: [HomeListCard]) {
        guard !cards.isEmpty else { return }
        var kept = cards
        if case .lists(let stored) = draft.binding {
            kept += stored.filter(\.isDrawable).dropFirst(HomeSection.listCardLimit) + stored.filter { !$0.isDrawable }
        }
        // The title follows the cards while it is the one they give.
        let followsChoice = draft.title.isEmpty || draft.title == Self.title(givenBy: listCards)
        let title = Self.title(givenBy: cards)
        // Titled first: a feed's one card is written as the section only when the section's title
        // is the card's name.
        let base = HomeSection(id: draft.id, layout: draft.layout, title: followsChoice ? title : draft.title,
                               subtitle: draft.subtitle, binding: draft.binding ?? .lists([]), isEnabled: draft.isEnabled,
                               parameters: draft.parameters)
        let written = base.settingCards(kept)
        change {
            $0.binding = written.binding
            $0.parameters = written.parameters
            if followsChoice { $0.title = title }
        }
    }

    /// The title cards give the section: only a list with no name of its own titles it, and only
    /// alone.
    private static func title(givenBy cards: [HomeListCard]) -> String {
        cards.count == 1 && !cards[0].binding.namesItsList ? cards[0].title : ""
    }

    /// The section at the end of the selected configuration. False when it has no binding yet.
    @discardableResult
    func add() -> Bool {
        guard isNew, let section = draft.section else { return false }
        store.edit { $0.appendSection(section) }
        return true
    }

    func delete() {
        guard !isNew else { return }
        store.edit { $0.removeSection(draft.id) }
    }

    private func change(_ apply: (inout Draft) -> Void) {
        var changed = draft
        apply(&changed)
        guard changed != draft else { return }
        draft = changed
        guard !isNew, let section = changed.section else { return }
        store.edit { $0.replaceSection(section) }
    }
}
