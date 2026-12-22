// Readr's single Highlights / Ask inspector, attached to the existing reader.
// Only presentation routes are adapted: annotations and AI keep their original
// view models, source context, actions, privacy gates and persisted stores.
import SwiftUI
import UIKit

extension ReaderContainerView {
    var readrInspectorPresentation: some ViewModifier {
        ReadrInspectorPresentation(
            routeIsPresented: showAIPanel || readrHighlightsRoute != nil,
            onDismiss: {
                showAIPanel = false
                if readrHighlightsRoute != nil { annotationsRoute = nil }
            }
        ) {
            readrInspectorContent
        }
    }

    var readrHighlightsRoute: AnnotationsSheetRoute? {
        guard let route = annotationsRoute else { return nil }
        if case .highlights = route { return route }
        return nil
    }

    /// The Contents toolbar anchor uses this filtered original route for its
    /// native popover / compact sheet. Highlights alone owns the inspector.
    var readrContentsSheetRoute: Binding<AnnotationsSheetRoute?> {
        Binding {
            guard let route = annotationsRoute else { return nil }
            if case .toc = route { return route }
            return nil
        } set: { route in
            // Only explicit reader actions open Contents. Native UIKit
            // presentation writebacks may dismiss it, but must not restore
            // an old item after a completed handoff to Search.
            if route == nil, let current = annotationsRoute, case .toc = current {
                annotationsRoute = nil
            }
        }
    }

    /// Called from the compact sheet's real onDismiss or the regular
    /// popover's completed UIKit disappearance. Clear before presenting, and
    /// discard a pending request when this reader has left navigation.
    func finishReadrContentsDismissal() {
        guard openSearchAfterAnnotationsDismiss else { return }
        openSearchAfterAnnotationsDismiss = false
        guard readerPresentationIsMounted, annotationsRoute == nil else { return }
        presentReadrSearch(fromDismissedContents: true)
    }

    var readrInspectorContent: some View {
        VStack(spacing: 0) {
            if UIDevice.current.userInterfaceIdiom != .phone || showAIPanel {
                inspectorTabs
            }
            if showAIPanel {
                aiSheet
                    .onDisappear {
                        guard !showAIPanel else { return }
                        resetAIInitialPresentation()
                    }
            } else if let route = readrHighlightsRoute {
                annotationsSheet(for: route)
                    .id(route.id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ReadrPalette(theme: settingsStore.theme).paper)
        .modifier(aiPanelDetentsModifier)
        .presentationDragIndicator(.visible)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readrReaderInspector")
    }

    // Readr ReaderView.inspectorTabs / inspectorTabButton at acfa21a0.
    private var inspectorTabs: some View {
        HStack(alignment: .bottom, spacing: 18) {
            inspectorTab(String(localized: "Highlights"), selected: !showAIPanel, isAsk: false,
                         identifier: "readrInspectorTabNotes") {
                showAIPanel = false
                annotationsRoute = .highlights(initialFilter: .all)
            }
            inspectorTab(String(localized: "\(ReadrDesign.aiGlyph) Ask"), selected: showAIPanel, isAsk: true,
                         identifier: "readrInspectorTabAI") {
                openReadrAsk()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .overlay(alignment: .bottom) {
            ReadrPalette(theme: settingsStore.theme).line.frame(height: 1)
        }
    }

    private func inspectorTab(
        _ title: String, selected: Bool, isAsk: Bool,
        identifier: String, action: @escaping () -> Void
    ) -> some View {
        let palette = ReadrPalette(theme: settingsStore.theme)
        let tint = isAsk ? palette.iris : palette.ink
        return Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? tint : palette.muted)
                .padding(.bottom, 8)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(selected ? tint : .clear).frame(height: 2)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // Use the existing readiness/consent and one-shot draft path. A toolbar
    // tap must not send any text to an AI provider by itself.
    func openReadrAsk(draft: String? = nil) {
        // A normal inspector reopen matches the reader toolbar. Only a
        // handoff with a draft should move directly into the conversation.
        if showAIPanel && draft == nil { return }
        // The reader made this draft from their own notes. It waits in the composer,
        // unsent, unless the PDF itself forbids taking its text.
        let allowsText = resolvedFingerprintFormat != .pdf
            || readrPDFCapabilities.aiTextExtractionUnavailableReason == nil
        pendingNavonSelection = draft.flatMap { text in
            allowsText ? NavonSelection(.compose, info: TextSelectionInfo(
                selectedText: text, startUTF16: 0, endUTF16: text.utf16.count), id: nil,
                reader: resolvedAICoordinator) : nil
        }
        navonSourceRequestPending = pendingNavonSelection != nil
        if resolvedAICoordinator.isAIAvailable {
            showAIPanel = true
        } else {
            // Close the inspector before presenting the existing readiness sheet.
            annotationsRoute = nil
            showAIPanel = false
            pendingOpenAIPanelAfterReadiness = pendingNavonSelection != nil
            showAIReadiness = true
        }
    }

    func resetAIInitialPresentation() {
        #if DEBUG
        aiPanelDetent = .medium
        #endif
    }
}

/// The window's side column for a reader's highlights and assistant.
///
/// It stands beside the tabs, not in the reader's page. That page is on a navigation stack,
/// and any stack inside it, even in a hosting controller, made SwiftUI pop the book and push
/// it again, which closed the panel; without one, the panel's title and buttons went to the
/// book's bar (iOS 27.2 simulator). Out here the assistant keeps its own bar.
@MainActor @Observable
final class ReaderColumnHost {
    fileprivate(set) var isPresented = false
    fileprivate(set) var content: AnyView?
    /// The window's width class. The page's own may change as the column narrows it.
    fileprivate(set) var isRegular = false
    @ObservationIgnored private var owner: UUID?
    @ObservationIgnored private var onClose: (() -> Void)?

    func show(_ content: AnyView, owner: UUID, onClose: @escaping () -> Void) {
        self.content = content
        self.owner = owner
        self.onClose = onClose
        if !isPresented { isPresented = true }
    }

    /// Only the reader that opened the column closes it.
    func hide(owner: UUID) {
        guard self.owner == owner else { return }
        self.owner = nil
        onClose = nil
        isPresented = false
        releaseContent()
    }

    fileprivate func closedByUser() {
        guard isPresented else { return }
        let close = onClose
        owner = nil
        onClose = nil
        isPresented = false
        releaseContent()
        close?()
    }

    /// The panel stays drawn while the column slides away, then lets go of the reader.
    private func releaseContent() {
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !isPresented { content = nil }
        }
    }
}

extension EnvironmentValues {
    /// Nil outside the app's root: the reader then shows its panel in a sheet.
    @Entry var readerColumnHost: ReaderColumnHost?
}

/// On the root tabs: shows what the reader in view puts in the column.
struct ReaderColumn: ViewModifier {
    @State private var host = ReaderColumnHost()
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        let isShown = host.isPresented && sizeClass == .regular
        content
            .environment(\.readerColumnHost, host)
            .inspector(isPresented: Binding(get: { isShown }, set: { shown in
                // A window that turns narrow hands the panel to the reader's sheet.
                if !shown && sizeClass == .regular { host.closedByUser() }
            })) {
                Group {
                    if let panel = host.content { panel } else { Color.clear }
                }
                .inspectorColumnWidth(min: 280, ideal: 340, max: 480)
            }
            .onChange(of: sizeClass, initial: true) { _, new in host.isRegular = new == .regular }
    }
}

/// Hands the reader's panel to the column each time the reader's view is evaluated.
private struct ReaderColumnContent: UIViewRepresentable {
    let host: ReaderColumnHost
    let isPresented: Bool
    let panel: AnyView
    let onClose: () -> Void

    @MainActor final class Coordinator {
        let owner = UUID()
        var host: ReaderColumnHost?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let (host, owner) = (host, context.coordinator.owner)
        context.coordinator.host = host
        let (isPresented, panel, onClose) = (isPresented, panel, onClose)
        // Not during this update: the column is another view's state.
        Task { @MainActor in
            if isPresented { host.show(panel, owner: owner, onClose: onClose) } else { host.hide(owner: owner) }
        }
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        let (host, owner) = (coordinator.host, coordinator.owner)
        Task { @MainActor in host?.hide(owner: owner) }
    }
}

/// The window's column at regular width, a sheet otherwise.
@MainActor
private struct ReadrInspectorPresentation<Panel: View>: ViewModifier {
    let routeIsPresented: Bool
    let onDismiss: () -> Void
    @ViewBuilder var panel: () -> Panel
    @Environment(\.readerColumnHost) private var column
    @Environment(\.readrAnnotationTheme) private var annotationTheme
    @State private var sheetVisible = false

    private var wantsColumn: Bool { routeIsPresented && column?.isRegular == true }
    private var wantsSheet: Bool { routeIsPresented && column?.isRegular != true }

    func body(content: Content) -> some View {
        content
            .background {
                if let column {
                    // The column is outside the reader, so what the reader sets goes along.
                    ReaderColumnContent(host: column, isPresented: wantsColumn, panel: wantsColumn
                        ? AnyView(panel().tint(ReadrDesign.ink).environment(\.readrAnnotationTheme, annotationTheme))
                        : AnyView(EmptyView()), onClose: onDismiss)
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
            }
            .sheet(isPresented: $sheetVisible) { panel() }
            .onChange(of: wantsSheet, initial: true) { _, visible in
                if sheetVisible != visible { sheetVisible = visible }
            }
            // UIKit can dismiss the sheet before SwiftUI publishes the new size class.
            // Cancel that dismissal as soon as the presenter changes or the route closes.
            .task(id: wantsSheet && !sheetVisible) {
                guard wantsSheet && !sheetVisible else { return }
                do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                if !Task.isCancelled && !sheetVisible { onDismiss() }
            }
    }
}

/// Non-observable callback ownership only: updating it emits no SwiftUI state
/// change and never changes the reader, panel route, or view models. The live
/// generation is refreshed with the bindings so retained callbacks can reject
/// an obsolete presenter even before an onChange callback would be delivered.
@MainActor
final class ReadrInspectorPresentationOwnership {
    struct Presentation: Equatable {
        let isRegular: Bool
        let isPresented: Bool
        let generation: UInt64
    }

    private var current = Presentation(
        isRegular: false, isPresented: false, generation: 0)

    func update(isRegular: Bool, isPresented: Bool) -> Presentation {
        if current.isRegular != isRegular || current.isPresented != isPresented {
            current = Presentation(isRegular: isRegular, isPresented: isPresented,
                                   generation: current.generation &+ 1)
        }
        return current
    }

    func binding(
        forRegular regular: Bool,
        presentation: Presentation,
        isPresented: Binding<Bool>
    ) -> Binding<Bool> {
        // Capture the retained reference, not an old environment value. A late
        // dismissal from a previous size class or opening cannot close its successor.
        let owner = self
        let presented = isPresented
        return Binding {
            presentation.isPresented && owner.isCurrent(presentation)
                && presentation.isRegular == regular && presented.wrappedValue
        } set: { shown in
            guard !shown, presentation.isPresented, owner.isCurrent(presentation),
                  presentation.isRegular == regular else { return }
            presented.wrappedValue = false
        }
    }

    private func isCurrent(_ presentation: Presentation) -> Bool {
        current == presentation
    }
}
