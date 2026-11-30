import Foundation
import Testing
@testable import vreader

@Suite("Readr live reader narration capabilities")
@MainActor
struct ReadrReaderCapabilitiesTests {
    @Test func accessibilityReadingDoesNotPresentAITextExtractionAsAvailable() {
        let accessible = ReadrPDFCapabilities(isAvailable: true, isLocked: false,
            allowsCopying: false, allowsContentAccessibility: true, allowsCommenting: false)
        #expect(accessible.canReadText)
        #expect(accessible.aiTextExtractionUnavailableReason == "This PDF does not allow text extraction for AI.")
        let allowed = ReadrPDFCapabilities(isAvailable: true, isLocked: false,
            allowsCopying: true, allowsContentAccessibility: false, allowsCommenting: false)
        #expect(allowed.aiTextExtractionUnavailableReason == nil)
        let locked = ReadrPDFCapabilities(isAvailable: true, isLocked: true,
            allowsCopying: true, allowsContentAccessibility: true, allowsCommenting: false)
        #expect(locked.aiTextExtractionUnavailableReason == "Unlock this PDF to use AI text tools.")
        #expect(ReadrPDFCapabilities.unavailable.aiTextExtractionUnavailableReason == "Open this PDF to use AI text tools.")
    }

    @Test(arguments: [
        (false, false, false, false, false),
        (false, false, true, true, false),
        (true, true, true, true, false),
        (true, false, false, false, false),
        (true, false, true, false, true),
        (true, false, false, true, true),
        (true, false, true, true, true)
    ])
    func pdfMenuUsesLiveReadPermissionWithoutChangingStaticCapabilities(
        available: Bool, locked: Bool, copy: Bool, accessibility: Bool, expected: Bool
    ) {
        let pdf = ReadrPDFCapabilities(isAvailable: available, isLocked: locked,
            allowsCopying: copy, allowsContentAccessibility: accessibility, allowsCommenting: false)
        let capabilities = ReadrReaderCapabilities.resolve(for: .pdf, pdf: pdf)
        #expect(capabilities.contains(.tts) == expected)
        #expect(capabilities.subtracting(.tts) == BookFormat.pdf.capabilities)
        #expect(!BookFormat.pdf.capabilities.contains(.tts))
        let popover = ReaderMorePopover(theme: .paper, ttsPlaying: false, autoTurnOn: false,
            autoTurnInterval: 5, formatCapabilities: capabilities, topInset: 0, onClose: {})
        #expect(popover.resolvedRows.contains(.readAloud) == expected)
    }

    @Test func nativeAndEPUBBaseCapabilitiesArePreservedIncludingComplexLayout() {
        for format in [BookFormat.txt, .md, .epub, .azw3] {
            let base = FormatCapabilities.capabilities(for: format, isComplexEPUB: true)
            #expect(ReadrReaderCapabilities.resolve(for: format, base: base, pdf: .unavailable) == base)
        }
    }

    @Test func permissionLossKeepsCancelAndStopReachableButCannotStartANewRead() {
        let unavailable = ReadrReaderCapabilities.resolve(for: .pdf, pdf: .unavailable)
        #expect(!ReadrReaderCapabilities.showsNarrationControl(capabilities: unavailable,
            isPreparing: false, isActive: false))
        #expect(ReadrReaderCapabilities.showsNarrationControl(capabilities: unavailable,
            isPreparing: true, isActive: false))
        #expect(ReadrReaderCapabilities.showsNarrationControl(capabilities: unavailable,
            isPreparing: false, isActive: true))
    }
}
