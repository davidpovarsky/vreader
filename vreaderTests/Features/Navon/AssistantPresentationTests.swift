import SwiftUI
import Testing
import UIKit
@testable import vreader

@Suite("Assistant presentation")
@MainActor
struct AssistantPresentationTests {
    @MainActor @Observable
    final class Source {
        var drawings = 0
        var inputs = 0
        @ObservationIgnored var panelsMade = 0
    }

    private struct Page: View {
        let source: Source

        var body: some View {
            Text(verbatim: "\(source.drawings)")
                .assistantPanel(isPresented: .constant(true), inputs: source.inputs) {
                    let _ = source.panelsMade += 1
                    Text(verbatim: "panel")
                }
        }
    }

    @Test("Drawing the page again does not hand the window a new panel")
    func aPanelIsHandedOverOnlyWhenItsInputsChange() async throws {
        let source = Source()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let host = UIHostingController(rootView: Page(source: source)
            .environment(\.assistantPresenter, AssistantPresenter()))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }

        func draw() async throws {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
        }
        try await draw()
        #expect(source.panelsMade == 1)

        for _ in 0..<5 {
            source.drawings += 1
            try await draw()
        }
        #expect(source.panelsMade == 1)

        source.inputs += 1
        try await draw()
        #expect(source.panelsMade == 2)
    }
}
