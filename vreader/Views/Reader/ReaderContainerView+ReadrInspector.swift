// Readr's single Highlights / Ask inspector, attached to the existing reader.
// Only presentation routes are adapted: annotations and AI keep their original
// view models, source context, actions, privacy gates and persisted stores.
import SwiftUI

extension ReaderContainerView {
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
