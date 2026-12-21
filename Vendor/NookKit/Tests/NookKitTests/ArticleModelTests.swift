import Foundation
import Testing
@testable import NookKit

@Suite("Article model", .serialized)
struct ArticleModelTests {
    private func host(allowed: Bool = true, ready: Bool = true) -> ArticleModel.Host {
        .init(isAllowed: { allowed }, isReady: { ready }, answer: { system, prompt, partial in
            partial("he"); partial("hello")
            return "hello from \(system) \(prompt)"
        })
    }

    @Test func nothingRunsWithoutAHostOrConsent() async {
        defer { ArticleModel.install(nil) }
        ArticleModel.install(nil)
        #expect(!ArticleModel.isAllowed)
        ArticleModel.install(host(allowed: false))
        #expect(await !ArticleModel.isReady())
        #expect(!NaturalTranslator.isAvailable)
        await #expect(throws: ArticleModel.Unavailable.self) {
            try await ArticleModel.complete(system: "s", prompt: "p")
        }
        await #expect(throws: ArticleModel.Unavailable.self) {
            for try await _ in ArticleModel.stream(system: "s", prompt: "p") {}
        }
    }

    @Test func consentWithoutAModelIsNotReady() async {
        defer { ArticleModel.install(nil) }
        ArticleModel.install(host(ready: false))
        #expect(ArticleModel.isAllowed)
        #expect(await !ArticleModel.isReady())
    }

    @Test func snapshotsEndWithTheCompleteAnswer() async throws {
        defer { ArticleModel.install(nil) }
        ArticleModel.install(host())
        var seen: [String] = []
        for try await text in ArticleModel.stream(system: "s", prompt: "p") { seen.append(text) }
        #expect(seen == ["he", "hello", "hello from s p"])
    }

    @Test func translationsSavedByEarlierVersionsStillDecode() throws {
        let saved = Data(#"{"sourceHash":"a","language":"Hebrew","translatedTitle":"t","markdown":"m","models":["gemini-3.6-flash"],"createdAt":0,"lastAccessedAt":0}"#.utf8)
        #expect(try JSONDecoder().decode(ArticleTranslationCache.Value.self, from: saved).markdown == "m")
        #expect(TranslationProvider.hanlin.rawValue == "gemini", "part of the saved cache keys")
    }
}
