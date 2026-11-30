import Foundation
import Testing
@testable import vreader

@Suite("Readr bilingual settings target the actual reader") @MainActor
struct ReadrBilingualSettingsScopeTests {
    @Test func sameBookInTwoReadersOpensOnlyTheAddressedSettings() {
        let firstToken = UUID(), secondToken = UUID()
        var firstTitles: [String] = [], secondTitles: [String] = []
        let first = BilingualTranslationSettingsObserver(bookFingerprintKey: "txt:same-book",
            onRequest: { firstTitles.append($0) }, readerToken: firstToken)
        let second = BilingualTranslationSettingsObserver(bookFingerprintKey: "txt:same-book",
            onRequest: { secondTitles.append($0) }, readerToken: secondToken)
        let request = notification(token: firstToken)
        first.receive(request)
        second.receive(request)
        #expect(firstTitles == ["Exact book title"])
        #expect(secondTitles.isEmpty)
    }

    @Test(arguments: [false, true])
    func boundReaderRejectsMissingOrDifferentToken(missing: Bool) {
        let ownToken = UUID()
        var calls = 0
        let observer = BilingualTranslationSettingsObserver(bookFingerprintKey: "txt:same-book",
            onRequest: { _ in calls += 1 }, readerToken: ownToken)
        observer.receive(notification(token: missing ? nil : UUID()))
        #expect(calls == 0)
    }

    @Test func matchingTokenCannotOpenAnotherBooksSettings() {
        let token = UUID()
        var calls = 0
        let observer = BilingualTranslationSettingsObserver(bookFingerprintKey: "txt:different-book",
            onRequest: { _ in calls += 1 }, readerToken: token)
        observer.receive(notification(token: token))
        #expect(calls == 0)
    }

    @Test(arguments: [false, true])
    func legacyStandaloneObserverKeepsOnlyItsUntargetedRoute(targeted: Bool) {
        var titles: [String] = []
        let observer = BilingualTranslationSettingsObserver(bookFingerprintKey: "txt:same-book",
            onRequest: { titles.append($0) })
        observer.receive(notification(token: targeted ? UUID() : nil))
        #expect(titles == (targeted ? [] : ["Exact book title"]))
    }

    private func notification(token: UUID?) -> Notification {
        Notification(name: .readerMoreTranslationSettings, object: nil,
            userInfo: ReadrReaderEventTarget.userInfo(readerToken: token, merging: [
                "fingerprintKey": "txt:same-book", "bookTitle": "Exact book title"
            ]))
    }
}
