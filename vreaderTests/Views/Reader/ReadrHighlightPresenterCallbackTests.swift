#if canImport(UIKit)
import Testing
import Foundation
import UIKit
import SwiftUI
@testable import vreader

@Suite("Readr highlight presenter callbacks")
@MainActor
struct ReadrHighlightPresenterCallbackTests {
    @Test func sameHighlightReopenUsesLatestActionDraftAndDismissCallbacks() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let root = UIViewController()
        let anchor = UIView(frame: CGRect(x: 20, y: 40, width: 200, height: 30))
        root.view.addSubview(anchor)
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let presenter = UIKitHighlightPopoverPresenter()
        let content = HighlightPopoverContent(id: UUID(), note: nil, highlightedText: "Exact",
            colorName: "yellow", createdAt: .distantPast, chapter: nil,
            sourceRect: CGRect(x: 1, y: 2, width: 30, height: 14), anchor: nil)
        var oldCalls = 0, latestCalls = 0
        let oldBinding = Binding(get: { "" }, set: { _ in oldCalls += 1 })
        presenter.presentCard(content, theme: .paper, mode: .reading, noteDraft: oldBinding,
            pressedColor: nil, in: anchor, onAction: { _ in oldCalls += 1 },
            onDismiss: { oldCalls += 1 })
        let originalHost = root.presentedViewController
        var latestDraft = "New"
        let latestBinding = Binding(get: { latestDraft }, set: {
            latestDraft = $0
            latestCalls += 1
        })
        presenter.presentCard(content, theme: .paper, mode: .editing, noteDraft: latestBinding,
            pressedColor: nil, in: anchor, onAction: { _ in latestCalls += 1 },
            onDismiss: { latestCalls += 1 })
        let host = try #require(root.presentedViewController as? UIHostingController<HighlightActionCardView>)
        #expect(host === originalHost)
        host.rootView.onAction(.copy)
        let card = host.rootView
        #expect(card.noteDraft == "New")
        card.noteDraft = "שָׁלוֹם 🌍 — New draft"
        #expect(card.noteDraft == latestDraft)
        #expect(latestDraft.utf8.elementsEqual("שָׁלוֹם 🌍 — New draft".utf8))
        host.rootView.onDismiss()
        let popover = try #require(host.popoverPresentationController)
        popover.delegate?.presentationControllerDidDismiss?(popover)
        #expect(oldCalls == 0)
        #expect(latestCalls == 4)
    }
}
#endif
