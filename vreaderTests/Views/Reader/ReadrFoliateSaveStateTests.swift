#if canImport(UIKit)
import Testing
import Foundation
@testable import vreader

@Suite("Readr Foliate failed-save retention")
struct ReadrFoliateSaveStateTests {
    @Test func failureRetainsOriginalSelectionAndUntrimmedDraftUntilRetryOrCancel() throws {
        let request = try makeRequest(note: "  Draft שָׁלוֹם 🌍\n ")
        var state = ReadrFoliateSaveState()
        state.begin(request)
        #expect(state.finish(id: request.id, succeeded: false))
        #expect(state.request == request)
        #expect(state.failed)
        state.begin(request)
        #expect(state.finish(id: request.id, succeeded: true))
        #expect(state.request == nil)
        #expect(!state.failed)
    }

    @Test func supersededOrDisappearedReaderIgnoresLateFailureAndSuccess() throws {
        let first = try makeRequest(note: "First")
        let second = try makeRequest(note: "Second")
        var state = ReadrFoliateSaveState()
        state.begin(first)
        state.begin(second)
        #expect(!state.finish(id: first.id, succeeded: false))
        #expect(state.request == second)
        state.cancel()
        #expect(!state.finish(id: second.id, succeeded: true))
        #expect(!state.finish(id: second.id, succeeded: false))
        #expect(state.request == nil)
    }

    private func makeRequest(note: String) throws -> ReadrFoliateSaveRequest {
        let key = DocumentFingerprint(contentSHA256: String(repeating: "a", count: 64),
            fileByteCount: 4096, format: .azw3).canonicalKey
        let selection = try #require(ReadrFoliateSelection(userInfo: [
            "fingerprintKey": key, "cfi": "epubcfi(/6/4)", "text": "Exact selected text"
        ], bookKey: key))
        return ReadrFoliateSaveRequest(selection: selection, color: .blue, note: note)
    }
}
#endif
