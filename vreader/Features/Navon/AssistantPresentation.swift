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
        // The conversation draws on the system background; the row above it does too.
        configuration: .init(initialMode: .inspector, placement: .trailing,
                             panelBackground: Color(.systemBackground)))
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

/// On an iPad's root tabs: keeps the tab bar away while a page asks (`hidesRootTabBar()`).
///
/// Hanlin's inspector puts the tabs in a split view. SwiftUI then leaves the bar over a book opened
/// from another tab than the first, whatever `.toolbar(.hidden, for: .tabBar)` says, and the
/// reader's own buttons lose their place to it (iOS 27.2 iPad simulator; without the inspector the
/// bar goes). UIKit's public switch still works. Without this the library's tabs cover the book.
struct AssistantTabBarGate: View {
    @ObservedObject var visibility: RootTabBarVisibility

    var body: some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            Representable(hides: visibility.isTabBarHidden).frame(width: 0, height: 0)
        }
    }

    private struct Representable: UIViewRepresentable {
        let hides: Bool
        func makeUIView(context: Context) -> GateView { GateView() }
        func updateUIView(_ view: GateView, context: Context) { view.hides = hides }
    }

    final class GateView: UIView {
        var hides = false {
            didSet { if hides != oldValue { apply() } }
        }
        private var observer: CFRunLoopObserver?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private var tabs: UITabBarController? {
            window?.rootViewController.flatMap(UITabBarController.first(in:))
        }

        private func apply() {
            stopHolding()
            guard let tabs else { return }
            guard hides else {
                if tabs.isTabBarHidden { tabs.setTabBarHidden(false, animated: false) }
                return
            }
            // Setting it once is not enough: SwiftUI shows the bar again as the push ends and on
            // later updates of any opened tab, and UIKit reports neither (`isTabBarHidden` sends
            // no KVO for them). So the answer is held while a page asks: one Bool is compared
            // before the run loop sleeps, ahead of Core Animation's commit, so no frame shows it.
            let observer = CFRunLoopObserverCreateWithHandler(
                nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 0
            ) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.hold() }
            }
            self.observer = observer
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
            hold()
        }

        private func hold() {
            guard window != nil else { return stopHolding() }
            guard let tabs, !tabs.isTabBarHidden else { return }
            tabs.setTabBarHidden(true, animated: false)
        }

        private func stopHolding() {
            if let observer { CFRunLoopObserverInvalidate(observer) }
            observer = nil
        }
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
