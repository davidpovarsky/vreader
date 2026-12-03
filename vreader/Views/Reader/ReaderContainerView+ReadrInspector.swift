// Readr's single Highlights / Ask inspector, attached to the existing reader.
// Only presentation routes are adapted: annotations and AI keep their original
// view models, source context, actions, privacy gates and persisted stores.
import SwiftUI

extension ReaderContainerView {
    var readrInspectorPresentation: some ViewModifier {
        ReadrInspectorPresentation(isPresented: readrInspectorIsPresented) {
            readrInspectorContent
        }
    }

    var readrInspectorIsPresented: Binding<Bool> {
        Binding {
            showAIPanel || readrHighlightsRoute != nil
        } set: { shown in
            if !shown {
                showAIPanel = false
                if readrHighlightsRoute != nil { annotationsRoute = nil }
            }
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
            if let route {
                annotationsRoute = route
            } else if let current = annotationsRoute, case .toc = current {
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
        showSearch = true
    }

    var readrInspectorContent: some View {
        VStack(spacing: 0) {
            if resolvedAICoordinator.isAIAvailable {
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
        .inspectorColumnWidth(min: 280, ideal: 340, max: 480)
        .modifier(aiPanelDetentsModifier)
        .presentationDragIndicator(.visible)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readrReaderInspector")
    }

    private var inspectorTabs: some View {
        HStack(spacing: 0) {
            inspectorTab("Highlights & Notes", symbol: "highlighter", selected: !showAIPanel,
                         identifier: "readrInspectorTabNotes") {
                showAIPanel = false
                annotationsRoute = .highlights(initialFilter: .all)
            }
            inspectorTab("AI", symbol: "sparkles", selected: showAIPanel,
                         identifier: "readrInspectorTabAI") {
                if readrHighlightsRoute != nil { annotationsRoute = nil }
                showAIPanel = true
            }
        }
        .overlay(alignment: .bottom) {
            ReadrPalette(theme: settingsStore.theme).line.frame(height: 0.5)
        }
    }

    private func inspectorTab(
        _ title: String, symbol: String, selected: Bool,
        identifier: String, action: @escaping () -> Void
    ) -> some View {
        let palette = ReadrPalette(theme: settingsStore.theme)
        return Button(action: action) {
            Label(title, systemImage: symbol)
                .readrSans(11, weight: selected ? .semibold : .regular, relativeTo: .caption)
                .foregroundStyle(symbol == "sparkles" ? palette.iris : palette.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if selected { palette.ink.frame(height: 1.5) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    func resetAIInitialPresentation() {
        aiInitialTab = .summarize
        #if DEBUG
        aiPanelDetent = .medium
        #endif
    }
}

/// Keep one reader subtree while compact windows use an explicitly owned sheet.
/// Regular windows use an inline inspector with the same panel content.
@MainActor
private struct ReadrInspectorPresentation<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    @ViewBuilder var panel: () -> Panel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var ownership = ReadrInspectorPresentationOwnership()

    func body(content: Content) -> some View {
        GeometryReader { geometry in
            layout(content: content, width: geometry.size.width)
        }
    }

    private func layout(content: Content, width: CGFloat) -> some View {
        // The split-view detail can be narrower than the regular-size window.
        // Reserve 44pt for each of the reader toolbar's ten controls.
        let inspectorWidth: CGFloat = 320
        let hasRoom = width >= inspectorWidth + 10 * 44 + 1
        let presentation = ownership.update(
            isRegular: sizeClass == .regular && hasRoom, isPresented: isPresented)
        // Avoid the native inspector preference bridge inside the split-view
        // destination. Keep the reader in a single stable subtree; mount the
        // regular panel only when requested and retain the compact sheet.
        return HStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if presentation.isRegular && presentation.isPresented {
                Divider()
                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        Button {
                            isPresented = false
                        } label: {
                            Image(systemName: "xmark")
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close inspector")
                        .accessibilityIdentifier("readrInspectorCloseButton")
                    }
                    panel()
                }
                .frame(width: inspectorWidth)
            }
        }
        .sheet(isPresented: ownership.binding(
            forRegular: false, presentation: presentation, isPresented: $isPresented)) {
            panel()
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
