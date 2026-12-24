// Native Readr toolbar panels around VReader's existing Search and TOC views.
// The toolbar anchor owns presentation. Compact layouts keep the original
// sheet completion callback; regular layouts use a native anchored popover.
// No search, TOC, annotation or locator state is owned by these adapters.

import SwiftUI

/// At a compact width the settings are a sheet of their own. A popover that the system adapts to a sheet
/// closed at the first upward swipe on iOS 27.2, instead of growing.
struct ReadrAppearancePanelPresentation: ViewModifier {
    @Binding var isPresented: Bool
    let panel: () -> ReaderSettingsPanel
    var isPDF = false

    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    func body(content: Content) -> some View {
        if sizeClass == .regular || (isPDF && isPad) {
            content.popover(isPresented: $isPresented) {
                if isPDF && isPad {
                    panel()
                        .frame(idealWidth: 320, maxWidth: 320)
                        .presentationCompactAdaptation(.popover)
                } else {
                    panel().frame(width: isPad ? 320 : nil)
                }
            }
        } else {
            content.sheet(isPresented: $isPresented) { panel() }
        }
    }
}

struct ReadrSearchPanelPresentation: ViewModifier {
    @Binding var isPresented: Bool
    let theme: ReaderThemeV2
    let panel: () -> AnyView
    var isPDF = false

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        if sizeClass == .regular {
            content.popover(isPresented: $isPresented, arrowEdge: .bottom) {
                if isPDF {
                    panel()
                        .frame(width: 360, height: typeSize.isAccessibilitySize ? 560 : 420)
                        .presentationBackground(ReadrPalette(theme: theme).elevated)
                } else {
                    panel()
                        .frame(minWidth: 320, idealWidth: 360,
                               minHeight: 320, idealHeight: typeSize.isAccessibilitySize ? 560 : 400)
                        .presentationBackground(ReadrPalette(theme: theme).elevated)
                }
            }
        } else {
            content.sheet(isPresented: $isPresented) {
                panel()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(ReadrPalette(theme: theme).elevated)
            }
        }
    }
}

struct ReadrContentsPanelPresentation: ViewModifier {
    @Binding var route: AnnotationsSheetRoute?
    let theme: ReaderThemeV2
    let panel: (AnnotationsSheetRoute) -> AnyView
    let onDismiss: @MainActor () -> Void
    var usesMeasuredPDFHeight = false

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isPresented: Binding<Bool> {
        Binding(get: { route != nil }, set: { if !$0 { route = nil } })
    }

    func body(content: Content) -> some View {
        if sizeClass == .regular {
            content.popover(item: $route, arrowEdge: .bottom) { presentedRoute in
                panel(presentedRoute)
                    // VReader retains tabs, counts and a pinned chapter filter
                    // in the source's 300pt panel. The remaining rows scroll.
                    .frame(width: typeSize.isAccessibilitySize ? 360 : 300,
                           height: usesMeasuredPDFHeight ? nil : (typeSize.isAccessibilitySize ? 560 : 420))
                    .background {
                        ReadrPopoverDismissalObserver(
                            isPresented: isPresented, onDismiss: onDismiss)
                            .frame(width: 1, height: 1)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .presentationBackground(ReadrPalette(theme: theme).elevated)
            }
        } else {
            content.sheet(item: $route, onDismiss: onDismiss) { presentedRoute in
                panel(presentedRoute)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(ReadrPalette(theme: theme).elevated)
            }
        }
    }
}
