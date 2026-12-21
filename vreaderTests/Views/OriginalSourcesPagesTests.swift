import Foundation
import Testing
@testable import vreader

@Suite("Original sources pages")
struct OriginalSourcesPagesTests {
    // MARK: Groups

    @Test func groupFieldSplitsTrimsAndDropsRepeats() {
        #expect(BookSourceGroups.names(in: " חסידות, Halacha ;חסידות，,") == ["חסידות", "Halacha"])
        #expect(BookSourceGroups.names(in: nil).isEmpty)
        #expect(BookSourceGroups.names(in: " , ").isEmpty)
    }

    @Test func movingChangesOneGroupAndKeepsTheRest() {
        #expect(BookSourceGroups.replacing("b", with: "x", in: "a,b,c") == "a,x,c")
        #expect(BookSourceGroups.replacing("b", with: "c", in: "a,b,c") == "a,c")
        #expect(BookSourceGroups.replacing("", with: "x", in: "a") == "a,x")
        #expect(BookSourceGroups.replacing("", with: "a", in: "a") == "a")
        #expect(BookSourceGroups.replacing("a", with: "", in: "a") == nil)
        #expect(BookSourceGroups.replacing("", with: "x", in: nil) == "x")
    }

    @MainActor @Test func groupingNamesTheSite() {
        #expect(BookSourceManager.domain(of: "https://WWW.Example.org/path") == "example.org")
        #expect(BookSourceManager.domain(of: "not an address") == nil)
    }

    // MARK: Chapters

    @Test func chapterBecomesTheSamePlainDocumentEveryTime() {
        let text = "פרק א\r\n\r\n  שורה\u{0} ראשונה \u{7}\n\n<script>x</script>\n"
        let document = BookSourceChapterFile.document(title: "פרק א", text: text)
        #expect(document == "פרק א\n\nשורה ראשונה\n\n<script>x</script>\n")
        #expect(document == BookSourceChapterFile.document(title: "פרק א", text: text))
    }

    @Test func blankChapterIsNoDocument() {
        #expect(BookSourceChapterFile.document(title: "One", text: " \n\t\n") == nil)
    }

    @Test func sourceAddressesAreWebOnes() {
        let source = BookSourceSnapshot(sourceURL: "https://site.example/books/", sourceName: "Site")
        #expect(source.address("/c/1.jpg")?.absoluteString == "https://site.example/c/1.jpg")
        #expect(source.address("file:///etc/hosts") == nil)
        #expect(source.address("javascript:alert(1)") == nil)
    }

    // MARK: Catalogs

    private func entry(_ links: [OPDSLink]) -> OPDSEntry {
        OPDSEntry(title: "Book", id: "id", author: nil, summary: nil, updated: nil, links: links)
    }

    private func acquisition(_ href: String, _ type: String?) -> OPDSLink {
        OPDSLink(rel: "http://opds-spec.org/acquisition", href: href, type: type, title: nil)
    }

    @Test func everyFormatIsOfferedAndEPUBComesFirst() {
        let item = OPDSBookItem(entry: entry([
            acquisition("b.cbz", nil), acquisition("b.pdf", "application/pdf"),
            acquisition("b.mobi", "application/x-mobipocket-ebook"), acquisition("b", "application/epub+zip")
        ]), baseURL: URL(string: "https://catalog.example/feed"))
        #expect(item.formats.map(\.fileExtension) == ["epub", "pdf", "mobi", "cbz"])
        #expect(item.formats.map(\.isSupported) == [true, true, true, false])
        #expect(Set(item.formats.map(\.id)).count == 4)
    }

    @Test func aFeedCannotOfferALocalFile() {
        let item = OPDSBookItem(entry: entry([acquisition("file:///private/book.epub", "application/epub+zip")]),
                                baseURL: URL(string: "https://catalog.example/feed"))
        #expect(item.formats.isEmpty)
    }

    @Test func catalogAddresses() {
        #expect(OPDSCatalogStore.normalizedURL(" catalog.example/opds ")?.absoluteString == "https://catalog.example/opds")
        #expect(OPDSCatalogStore.normalizedURL("http://127.0.0.1:8080/feed.xml")?.absoluteString
            == "http://127.0.0.1:8080/feed.xml")
        #expect(OPDSCatalogStore.normalizedURL("ftp://catalog.example") == nil)
        #expect(OPDSCatalogStore.normalizedURL("  ") == nil)
    }
}
