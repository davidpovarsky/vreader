import Foundation
import Testing
@testable import vreader

@Suite("Yuedu connected sources projection")
struct YueduConnectedSourcesProjectionTests {
    @Test func emptyShelfStillExposesSources() {
        let entries = ConnectedSourcesProjection.entries(catalogs: [], bookCount: 0, pdfCount: 0)
        #expect(entries.map(\.route) == [.allBooks, .pdfs, .hebrewBooks])
        #expect(entries[0].count == 0)
        #expect(entries[1].count == 0)
    }

    @Test func uniqueCatalogIdentityAndCredentialFreeSubtitle() {
        let a = UUID()
        let b = UUID()
        let entries = ConnectedSourcesProjection.entries(
            catalogs: [
                OPDSSavedCatalog(id: a, name: "ספרייה", url: "https://user:secret@example.org/catalog?token=hidden", username: "user", password: "secret"),
                OPDSSavedCatalog(id: a, name: "Duplicate", url: "https://duplicate.example"),
                OPDSSavedCatalog(id: b, name: "ספרייה", url: "not a URL")
            ], bookCount: 7, pdfCount: 2
        )
        #expect(entries.count == 5)
        #expect(entries[0].count == 7)
        #expect(entries[1].count == 2)
        #expect(entries[3].route == .catalog(a))
        #expect(entries[4].route == .catalog(b))
        #expect(entries[3].title == entries[4].title)
        #expect(entries[3].subtitle == "example.org")
        #expect(entries[4].subtitle == nil)
        #expect(Set(entries.map(\.id)).count == entries.count)
    }
}
