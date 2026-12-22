import HanlinChatPresentation
import SwiftUI
import UIKit

/// Hanlin's own sheet and inspector, once per window, as in Lorvex.
///
/// It is attached outside the tabs. The assistant brings a navigation stack, and one inside a
/// reader's page, which is on a stack itself, made SwiftUI pop the book (iOS 27.2 simulator).
/// The SDK owns the presentation; the page that opened it owns the conversation.
@MainActor @Observable
final class AssistantPresenter {
    let controller = HanlinChatPresentationController(
        configuration: .init(initialMode: .inspector, placement: .trailing))
    fileprivate private(set) var content: AnyView?
    @ObservationIgnored private var owner: UUID?
    @ObservationIgnored private var onClose: (() -> Void)?

    func open(_ content: AnyView, owner: UUID, onClose: @escaping () -> Void) {
        if self.owner != owner { self.onClose?() }
        self.content = content
        self.owner = owner
        self.onClose = onClose
        // During a dismissal this does nothing; `phaseChanged` opens it afterwards.
        controller.present()
    }

    func update(_ content: AnyView, owner: UUID) {
        if self.owner == owner { self.content = content }
    }

    /// Only the page that opened the panel closes it.
    func close(owner: UUID) {
        guard self.owner == owner else { return }
        self.owner = nil
        onClose = nil
        controller.dismiss()
    }

    fileprivate func phaseChanged(_ phase: HanlinChatPresentationState.Phase) {
        switch phase {
        case .dismissing(_, next: nil):
            // Closed by the user: the page hears of it now, the panel stays drawn until it is gone.
            let close = onClose
            owner = nil
            onClose = nil
            close?()
        case .closed:
            if owner == nil { content = nil } else { controller.present() }
        default: break
        }
    }
}

extension EnvironmentValues {
    @Entry var assistantPresenter: AssistantPresenter?
}

/// On a window's root, and on a cover that shows a reader over it.
struct AssistantPresentation: ViewModifier {
    @State private var presenter = AssistantPresenter()

    private var labels: HanlinLauncherLabels {
        .init(title: String(localized: "AI Assistant"), close: String(localized: "Close"),
              sheet: String(localized: "Open in Sheet"), inspector: String(localized: "Open in Side Panel"))
    }

    func body(content: Content) -> some View {
        content
            .environment(\.assistantPresenter, presenter)
            .hanlinChatPresentation(controller: presenter.controller, labels: labels) { _ in
                if let panel = presenter.content { panel }
            }
            .onChange(of: presenter.controller.state.phase) { _, phase in presenter.phaseChanged(phase) }
    }
}

extension View {
    /// Shows `panel` in the window's Hanlin presentation while `isPresented`.
    func assistantPanel<Panel: View>(isPresented: Binding<Bool>, @ViewBuilder panel: @escaping () -> Panel) -> some View {
        modifier(AssistantPanel(isPresented: isPresented, panel: panel))
    }
}

private struct AssistantPanel<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    @ViewBuilder var panel: () -> Panel
    @Environment(\.assistantPresenter) private var presenter
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        content
            .background {
                if isPresented, let presenter {
                    AssistantPanelContent(presenter: presenter, owner: owner, panel: AnyView(panel()))
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: isPresented, initial: true) { _, shown in
                if shown {
                    presenter?.open(AnyView(panel()), owner: owner) { isPresented = false }
                } else {
                    presenter?.close(owner: owner)
                }
            }
            .onDisappear {
                presenter?.close(owner: owner)
                isPresented = false
            }
    }
}

/// Hands the panel over again each time the page that owns it is evaluated.
private struct AssistantPanelContent: UIViewRepresentable {
    let presenter: AssistantPresenter
    let owner: UUID
    let panel: AnyView

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let (presenter, owner, panel) = (presenter, owner, panel)
        // Not during this update: the presentation is another view's state.
        Task { @MainActor in presenter.update(panel, owner: owner) }
    }
}
