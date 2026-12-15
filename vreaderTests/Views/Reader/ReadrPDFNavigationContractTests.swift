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

    @Test(arguments: [0, 1])
    func splitSurrogateCannotMasqueradeAsAReplacementCharacter(half: Int) {
        let prefix = "שָׁלוֹם "
        let text = prefix + "🙂 \u{FFFD}"
        let digest = ReadrPDFSourceDigest.sha256(text)
        let split = prefix.utf16.count + half
        let invalid = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: split, endUTF16: split + 1),
            expectedText: "\u{FFFD}", pageTextSHA256: digest)
        #expect(invalid.validatedRange(in: text) == nil)

        let emojiStart = prefix.utf16.count
        let emoji = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: emojiStart, endUTF16: emojiStart + 2),
            expectedText: "🙂", pageTextSHA256: digest)
        #expect(emoji.validatedRange(in: text) == NSRange(location: emojiStart, length: 2))

        let replacement = text.utf16.count - 1
        let literal = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: replacement, endUTF16: replacement + 1),
            expectedText: "\u{FFFD}", pageTextSHA256: digest)
        #expect(literal.validatedRange(in: text) == NSRange(location: replacement, length: 1))
    }

    @Test func niqqudIsExactAtScalarBoundariesInsideTheHebrewCharacter() {
        let base = "ש"
        let marks = "\u{05B8}\u{05C1}"
        let text = base + marks + "לוֹם 🙂"
        let start = base.utf16.count
        let length = marks.utf16.count
        let target = ReadrPDFTextTarget(pageIndex: 0,
            range: UTF16Range(startUTF16: start, endUTF16: start + length),
            expectedText: marks, pageTextSHA256: ReadrPDFSourceDigest.sha256(text))
        #expect(target.validatedRange(in: text) == NSRange(location: start, length: length))
        #expect(target.narrationUTF16Offset(in: text) == nil)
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
