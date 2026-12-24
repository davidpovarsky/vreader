// Native Readr toolbar panels around VReader's existing Search and TOC views.
// The toolbar anchor owns presentation. Compact layouts keep the original
// sheet completion callback; regular layouts use a native anchored popover.
// No search, TOC, annotation or locator state is owned by these adapters.

import SwiftUI

extension View {
    /// Apple's own lists and forms on the reader's page colours: the system draws the rows and bars,
    /// the theme supplies only what is behind them.
    func readerNativePanel(_ theme: ReaderThemeV2) -> some View {
        scrollContentBackground(.hidden)
            .background(ReadrPalette(theme: theme).canvas.ignoresSafeArea())
            .tint(ReadrPalette(theme: theme).ink)
            .readrReaderScheme(theme)
    }
}

/// The system's close button, under the identifier every reader panel shares.
struct ReaderPanelCloseButton: View {
    var identifier = "sheetCloseButton"
    let action: () -> Void

    var body: some View {
        Button(role: .close, action: action)
            .accessibilityLabel("Close")
            .accessibilityIdentifier(identifier)
    }
}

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
            content.popover(isPresented: $isPresented, arrowEdge: .bottom) {
                if isPDF && isPad {
                    panel()
                        .frame(width: 380, height: 420)
                        .presentationCompactAdaptation(.popover)
                } else {
                    panel().frame(width: isPad ? 380 : nil, height: isPad ? 620 : nil)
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
                panel()
                    .frame(width: 380, height: typeSize.isAccessibilitySize ? 640 : 520)
                    .presentationBackground(ReadrPalette(theme: theme).canvas)
            }
        } else {
            content.sheet(isPresented: $isPresented) {
                panel()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(ReadrPalette(theme: theme).canvas)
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
                    .frame(width: 380, height: typeSize.isAccessibilitySize ? 640 : 560)
                    .background {
                        ReadrPopoverDismissalObserver(
                            isPresented: isPresented, onDismiss: onDismiss)
                            .frame(width: 1, height: 1)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .presentationBackground(ReadrPalette(theme: theme).canvas)
            }
        } else {
            content.sheet(item: $route, onDismiss: onDismiss) { presentedRoute in
                panel(presentedRoute)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(ReadrPalette(theme: theme).canvas)
            }
        }
    }
}
