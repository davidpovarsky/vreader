import Foundation
import Testing
@testable import vreader

@Suite("Readr PDF navigation retains exact page source evidence")
struct ReadrPDFNavigationContractTests {
    @Test func repeatedLiteralMatchKeepsItsOwnUTF16Range() throws {
        let text = "שָׁלוֹם 👩🏽‍💻 cafe\u{301} needle then needle"
        let range = (text as NSString).range(of: "needle", options: .backwards)
        let target = ReadrPDFTextTarget(pageIndex: 3,
            range: UTF16Range(startUTF16: range.location, endUTF16: NSMaxRange(range)),
            expectedText: "needle", pageTextSHA256: ReadrPDFSourceDigest.sha256(text))
        #expect(target.validatedRange(in: text) == range)
        #expect(target.pageIndex == 3)
        #expect(range.location > (text as NSString).range(of: "needle").location)
    }

    @Test func canonicallyEquivalentTextDoesNotMasqueradeAsTheIndexedSource() {
        let original = "cafe\u{301} needle"
        let range = (original as NSString).range(of: "needle")
        let target = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: range.location, endUTF16: NSMaxRange(range)),
            expectedText: "needle", pageTextSHA256: ReadrPDFSourceDigest.sha256(original))
        #expect(target.validatedRange(in: original) != nil)
        #expect(target.validatedRange(in: original.precomposedStringWithCanonicalMapping) == nil)
        #expect(target.validatedRange(in: "changed needle") == nil)
    }

    @Test(arguments: [(-1, 2), (0, 0), (3, 2), (0, 30), (Int.max, Int.max)])
    func invalidRangesNeverReachPDFKit(bounds: (Int, Int)) {
        let text = "needle"
        let target = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: bounds.0, endUTF16: bounds.1),
            expectedText: "needle", pageTextSHA256: ReadrPDFSourceDigest.sha256(text))
        #expect(target.validatedRange(in: text) == nil)
    }

    @Test func aMatchingDigestWithoutTheLiteralMatchDoesNotProveNavigation() {
        let text = "needle"
        let target = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: 0, endUTF16: 6), expectedText: "other!",
            pageTextSHA256: ReadrPDFSourceDigest.sha256(text))
        #expect(target.validatedRange(in: text) == nil)
    }

    @Test func typedNavigationKeepsTheExistingReaderTokenContract() throws {
        let token = UUID()
        let target = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: 0, endUTF16: 6), expectedText: "needle",
            pageTextSHA256: ReadrPDFSourceDigest.sha256("needle"))
        let note = Notification(name: .readerNavigateToLocator, userInfo:
            ReadrPDFNavigationRequest.userInfo(target: target, readerToken: token))
        #expect(ReadrPDFNavigationRequest.textTarget(from: note) == target)
        #expect(AIReaderNavigationTarget.accepts(note, readerToken: token))
        #expect(!AIReaderNavigationTarget.accepts(note, readerToken: UUID()))
    }

    @Test func accessibilityPermissionDoesNotGrantCopySearchOrAnnotations() {
        let access = ReadrPDFCapabilities(isAvailable: true, isLocked: false,
            allowsCopying: false, allowsContentAccessibility: true, allowsCommenting: true)
        #expect(access.canReadText)
        #expect(!access.canSearchText)
        #expect(!access.canSelectText)
        #expect(!access.canCreateAnnotations)
        #expect(!ReadrPDFCapabilities.unavailable.canReadText)
    }
}
