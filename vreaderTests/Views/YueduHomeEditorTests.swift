import Foundation
import Testing
@testable import vreader

@Suite("Original Yuedu home editor")
struct YueduHomeEditorTests {
    @Test func allLayoutsRoundTrip() throws {
        for style in HomeLayoutStyle.allCases {
            let section = HomeSection(layout: HomeSectionLayout(style: style), binding: .bookshelf)
            let restored = try JSONDecoder().decode(HomeSection.self, from: JSONEncoder().encode(section))
            #expect(restored.layout.style == style)
            #expect(restored == section)
        }
        #expect(HomeLayoutStyle.allCases.count == 18)
    }
    @Test func reorderingPreservesUnknownSections() {
        let a = HomeSection(layout: .init(style: .row), binding: .bookshelf)
        let unknown = HomeSection(layout: .init(rawValue: "future"), binding: .unknown(.object(["type": .string("future")])))
        let b = HomeSection(layout: .init(style: .list), binding: .latest)
        var page = HomePage(sections: [a, unknown, b])
        page.moveEditable(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        #expect(page.sections.map(\.id) == [b.id, unknown.id, a.id])
        let before = page
        page.moveEditable(fromOffsets: IndexSet(integer: 999), toOffset: 0)
        page.moveEditable(fromOffsets: IndexSet(integer: 0), toOffset: 999)
        #expect(page == before)
        page.setEnabled(false, section: a.id)
        #expect(page.sections.last?.isEnabled == false)
        page.setLayout(.init(style: .heroCards), section: a.id)
        #expect(page.sections.last?.layout.style == .heroCards)
        page.removeSection(b.id)
        #expect(page.sections.map(\.id) == [unknown.id, a.id])
    }
    @MainActor @Test func persistenceAndIdentity() throws {
        let suite = "YueduHomeEditorTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = HomePageStore(defaults: defaults)
        let initial = try #require(store.page)
        let id = try #require(initial.sections.first?.id)
        store.edit { $0.setLayout(.init(style: .heroGrid), section: id) }
        let restored = HomePageStore(defaults: defaults)
        #expect(restored.page?.sections.first?.id == id)
        #expect(restored.page?.sections.first?.layout.style == .heroGrid)
        #expect(restored.page?.sections.count == initial.sections.count)
    }
    @MainActor @Test func futureSchemaIsNotOverwritten() throws {
        let suite = "YueduHomeFutureTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var future = HomePageStore.initialPage
        future.schemaVersion = HomePage.currentSchemaVersion + 1
        let original = try JSONEncoder().encode(future)
        let key = "vreader.yuedu.home.sections.v1"
        defaults.set(original, forKey: key)
        let store = HomePageStore(defaults: defaults)
        #expect(!store.canEdit)
        store.edit { $0.sections.removeAll() }
        #expect(defaults.data(forKey: key) == original)
    }
}
