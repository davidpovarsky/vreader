// Reader AI modes inside one stable navigation owner: the native principal
// header for a sheet, Readr's slim content header for an inspector column.
// Provider selection, summary scopes, translation, chat sessions,
// permissions and streaming remain owned by VReader's existing view models.
//
// Key decisions:
// - Uses AIAssistantViewModel for summarization state management.
// - Uses AITranslationViewModel for translation with bilingual display.
// - Uses AIChatViewModel for multi-turn chat with book context.
// - Segmented picker at the top switches between Summarize, Translate, and Chat tabs.
// - The Summarize tab body is the re-skinned `AISummaryTabView`
//   (feature #65 WI-1) — its summary card's Share chip presents a
//   `ShareActivityView` carrying the summary text.
// - The Chat tab body is the re-skinned `AIChatView` (feature #65
//   WI-2) — it takes the v2 `theme` for its bubble forms + pill input.
// - Done is a native confirmation toolbar action.
// - The feature-#50 in-reader provider picker is preserved — it sits in
//   the content row below the toolbar so provider names cannot displace Done.
// - Locator and text content passed in from the reader container.
//
// @coordinates-with: AIAssistantViewModel.swift, AITranslationViewModel.swift,
//   AIChatViewModel.swift, AISummaryTabView.swift, ShareSheet.swift,
//   ReaderContainerView.swift, ReaderSheetChrome.swift,
//   ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-panels.jsx`

#if canImport(UIKit)
import SwiftUI

/// The active tab in the AI reader panel.
enum AIReaderTab: String, CaseIterable, Identifiable {
    case summarize = "Summarize"
    case translate = "Translate"
    case chat = "Chat"

    var id: String { rawValue }
}

/// Bottom sheet panel showing AI summarization and translation results.
struct AIReaderPanel: View {

    /// The AI assistant view model (shared with the reader).
    @Bindable var viewModel: AIAssistantViewModel

    /// The translation view model for bilingual translation.
    @Bindable var translationViewModel: AITranslationViewModel

    /// The chat view model for multi-turn AI chat.
    @Bindable var chatViewModel: AIChatViewModel

    /// The current locator for context extraction.
    let locator: Locator

    /// The section-window text content — used by the Chat / Translate
    /// tabs (their context is the current section, unchanged by #69).
    let textContent: String

    /// Feature #69: the FULL flattened book text — the Summarize tab's
    /// source for scoped (Section / Chapter / Book-so-far) extraction.
    /// Required (not optional / defaulted): a scoped summary must run on
    /// the full book text, never a section snippet. The single caller
    /// (`aiSheet`) passes `loadedTextContent ?? ""`; an empty value is a
    /// clean context-error path inside the view model, not a silent
    /// snippet fallback.
    let fullTextContent: String

    /// Feature #69: the chapter span containing the locator, for the
    /// Summarize tab's Chapter scope. `nil` → Chapter degrades to Section.
    let chapterBounds: ChapterBounds?

    /// The book format (determines context extraction strategy).
    let format: BookFormat

    /// Feature #177 WI-4 exact live-document context source for Summarize.
    var resolveStructuredSummaryContext: AISummaryContextResolver? = nil

    /// Dismiss action provided by the presenting sheet.
    let onDismiss: () -> Void

    /// Visual-identity-v2 theme tokens for the sheet chrome (feature
    /// #60 WI-10). Defaults to `.paper` so existing callers / previews
    /// that omit it keep working.
    var theme: ReaderThemeV2 = .paper

    /// Initial tab to show (e.g., .translate from readerTranslateRequested). (bug #95)
    var initialTab: AIReaderTab = .summarize

    /// The reader can retain the current mode when a size-class change moves
    /// this panel between a compact sheet and a regular inspector. Omit the
    /// binding to keep the standalone initial-tab/local-state behavior.
    var tabSelection: Binding<AIReaderTab>? = nil
    var chatDraft: Binding<String>? = nil

    /// Changes visible chrome within this panel's NavigationStack. The optional
    /// tab binding retains the selected mode across presenter changes; the
    /// existing view models remain owned by the reader.
    var isEmbeddedInInspector: Bool = false

    /// The mounted source may be readable for accessibility without permission
    /// to extract book text for AI. Keep the native panel and explicit Close.
    var sourceUnavailableReason: String? = nil

    @State private var localSelectedTab: AIReaderTab = .summarize

    /// The currently selected tab. `internal` (not `private`) so the Bug
    /// #255 DebugBridge AI-action observer (a sibling-file extension) can
    /// switch the tab to match the fired action before invoking the
    /// view-model path — the same tab the chrome would land on.
    var selectedTab: AIReaderTab {
        get { tabSelection?.wrappedValue ?? localSelectedTab }
        nonmutating set {
            if let tabSelection {
                tabSelection.wrappedValue = newValue
            } else {
                localSelectedTab = newValue
            }
        }
    }

    /// Feature #50 WI-7: in-reader provider picker. Owned by this view
    /// so its state survives tab changes and stays in sync with the
    /// shared ProviderProfileStore across reopens. Constructed once on
    /// init; the @State wrapper preserves the instance across body
    /// re-evaluations.
    @State private var providerPickerViewModel = AIProviderPickerViewModel()

    /// Feature #65 WI-1: the summary text to share. Set by the
    /// `AISummaryTabView` summary card's Share chip; presenting the
    /// `.sheet(item:)` with a non-nil value shows `ShareActivityView`.
    @State private var summaryShareItem: SummaryShareItem?

    var body: some View {
        Group {
            if isEmbeddedInInspector {
                // The reader already owns navigation and the inspector header.
                panelContent
            } else {
                NavigationStack {
                    panelContent
                        .navigationTitle("AI Assistant")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar(.visible, for: .navigationBar)
                        .toolbar {
                            ToolbarItem(placement: .principal) {
                                AIReaderPanelHeader(theme: theme)
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button(action: onDismiss) {
                                    Text("Done")
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Rectangle())
                                }
                                .accessibilityLabel("Close")
                                .accessibilityIdentifier("aiPanelDoneButton")
                            }
                        }
                }
            }
        }
        .tint(ReadrPalette(theme: theme).ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("aiReaderPanel")
        .onAppear {
            // A reader-owned selection is already seeded by its open action.
            // Reappearing in another presenter must not overwrite that mode.
            if tabSelection == nil { selectedTab = initialTab } // bug #95
        }
        .sheet(item: $summaryShareItem) { item in
            ShareActivityView(activityItems: [item.text])
                .ignoresSafeArea()
        }
        .modifier(debugAIActionObserver)
    }

    private var panelContent: some View {
        VStack(spacing: 0) {
            if isEmbeddedInInspector {
                AIReaderInspectorHeader(theme: theme, onClose: onDismiss)
            }
            if let sourceUnavailableReason {
                VStack(alignment: .leading, spacing: 12) {
                    Text(sourceUnavailableReason)
                        .readrSans(14, relativeTo: .body)
                        .accessibilityIdentifier("pdfAITextUnavailable")
                    Text("You can continue viewing the original PDF pages.")
                        .readrSans(12, relativeTo: .caption)
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                availableContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ReadrPalette(theme: theme).paper)
    }

    private var availableContent: some View {
        VStack(spacing: 0) {
        HStack(spacing: 12) {
            AIProviderPicker(viewModel: providerPickerViewModel)
                .font(.caption)
                .tint(ReadrPalette(theme: theme).iris)
            Spacer(minLength: 0)
            Text("with this book's context")
                .font(.caption2)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)

        // Bug #315: the system `.segmented` Picker washed out on the
        // cream sheet (same class as #298). Reuse the landed
        // `ThemedSegmentedPicker` (controlTrack trough + legible elevated
        // pill, per-theme) so active/inactive tabs read on
        // Paper/Sepia/Dark/OLED. Rule-51-exempt (reuses the #298/#1329
        // token + component).
        ThemedSegmentedPicker(
            options: AIReaderTab.allCases.map { (title: $0.rawValue, value: $0) },
            selection: tabSelection ?? $localSelectedTab,
            theme: theme,
            accessibilityLabel: "Mode",
            accessibilityIdentifier: "aiReaderTabPicker"
        )
        .padding(.horizontal, 16)
        .padding(.vertical, 8)

        ReadrPalette(theme: theme).line.frame(height: 0.5)

        switch selectedTab {
        case .summarize:
            AISummaryTabView(
                viewModel: viewModel,
                locator: locator,
                // Feature #69: the Summarize tab scopes its
                // summary over the FULL book text (required).
                fullTextContent: fullTextContent,
                chapterBounds: chapterBounds,
                format: format,
                resolveStructuredContext: resolveStructuredSummaryContext,
                theme: theme,
                onShare: { summaryShareItem = SummaryShareItem(text: $0) }
            )
        case .translate:
            TranslationPanel(
                viewModel: translationViewModel,
                locator: locator,
                textContent: textContent,
                format: format,
                theme: theme
            )
        case .chat:
            AIChatView(viewModel: chatViewModel, theme: theme, readerDraft: chatDraft)
        }
        }
    }

    /// Bug #255 — the DebugBridge AI-action observer. In Release this is an
    /// identity modifier (no observer); in DEBUG it attaches the
    /// `.debugBridgeAIAction` `.onReceive` that fires the SAME view-model
    /// path the chrome buttons trigger, so the AI-response-card render states
    /// become CU-free verifiable. Factored behind a computed modifier so the
    /// `#if DEBUG` doesn't fragment the SwiftUI `body`.
    private var debugAIActionObserver: some ViewModifier {
        #if DEBUG
        return ReaderDebugBridgeAIActionObserver { action, scope, text in
            guard sourceUnavailableReason == nil else { return }
            handleDebugAIAction(action: action, scope: scope, text: text)
        }
        #else
        return EmptyModifier()
        #endif
    }
}

/// Feature #65 WI-1: an `Identifiable` wrapper so the summary text can
/// drive a `.sheet(item:)` presenting `ShareActivityView`. A fresh
/// `id` per instance means each Share tap re-presents the sheet.
struct SummaryShareItem: Identifiable {
    let id = UUID()
    let text: String
}
#endif
