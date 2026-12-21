// Readr's plain paper search field inside an elevated native panel.
// VReader's query binding, auto-focus, Clear and Cancel actions are unchanged.
// The original 44pt hit targets remain, including at larger text sizes.
//
// Scope reconciliation (plan §2.1): the design's "This book / All
// books" scope toggle is OUT of scope for feature #63 — `SearchView`
// searches a single book. This is a single-scope, in-book bar; the
// toggle is omitted rather than shown disabled.
//
// Key decisions:
// - `@FocusState` replicates the system bar's auto-focus (plan risk §2)
//   so the field is ready for input as soon as the sheet opens.
// - The clear button mutates `viewModel.query`; the static `clear(_:)`
//   helper makes that mutation testable without rendering.
// - Geometry / palette from `ReaderThemeV2` tokens — design parity with
//   the rest of the feature #60 v2 chrome.
// - The text field and "Cancel" button each carry a >=44 pt `minHeight`
//   tappable frame + rectangular content shape (Bug #224): SwiftUI sizes
//   neither element to the HIG 44 pt touch-target minimum on its own.
//
// @coordinates-with: SearchView.swift, SearchViewModel.swift,
//   ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-search.jsx`

import SwiftUI

/// The re-skinned search sheet's custom search bar.
struct SearchBar: View {
    /// The search view-model whose `query` the field is bound to.
    @Bindable var viewModel: SearchViewModel
    /// Visual-identity-v2 theme tokens for the bar surface + ink.
    let theme: ReaderThemeV2
    /// Placeholder copy — the design's `Search {book title}`.
    let placeholder: String
    /// Runs when the "Cancel" button is tapped (dismisses the sheet).
    let onCancel: () -> Void
    var onSubmit: (() -> Void)? = nil

    /// Drives auto-focus on appear — replicates the system search bar.
    @FocusState private var fieldFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            field
            if viewModel.supportsPDFSearchModes {
                modeMenu
            }
            cancelButton
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: - Field

    /// The source's plain field, with VReader's existing clear affordance.
    private var field: some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: $viewModel.query,
                      prompt: Text(placeholder).foregroundStyle(ReadrPalette(theme: theme).muted))
                .readrSans(12.5, relativeTo: .callout)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { onSubmit?() }
                .focused($fieldFocused)
                // Bug #224: SwiftUI sizes a `TextField`'s accessibility
                // element to its ~19 pt text line — below the 44 pt HIG
                // touch-target minimum. A >=44 pt tappable frame plus a
                // rectangular content shape gives motor-impaired /
                // Switch Control users a HIG-compliant target.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityIdentifier("searchTextField")

            if !viewModel.query.isEmpty {
                Button {
                    Self.clear(viewModel)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("searchClearButton")
            }
        }
        // Bug #224: the field's height is governed by the `TextField`'s
        // 44 pt `minHeight` tappable frame (HIG touch-target minimum).
        // Vertical padding is therefore omitted — adding it would stack
        // on top of the 44 pt and oversize the drawn field surface.
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(ReadrPalette(theme: theme).paper)
        )
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(ReadrPalette(theme: theme).line, lineWidth: 1))
        .disabled(viewModel.sourceUnavailableReason != nil)
        .onAppear { fieldFocused = viewModel.sourceUnavailableReason == nil }
        .onChange(of: viewModel.sourceUnavailableReason) { _, reason in
            fieldFocused = reason == nil
        }
    }

    /// Keep the source Readr search field compact. Advanced modes are
    /// available through one native menu, even while the index is preparing.
    private var modeMenu: some View {
        Menu {
            Picker("PDF search mode", selection: $viewModel.pdfSearchMode) {
                ForEach(ReadrPDFSearchMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 19))
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("PDF search mode")
        .accessibilityValue(viewModel.pdfSearchMode.title)
        .accessibilityIdentifier("pdfSearchModeMenu")
    }

    /// The plain trailing Cancel action closes the native presentation.
    private var cancelButton: some View {
        Button("Cancel", action: onCancel)
            .readrSans(12.5, weight: .medium, relativeTo: .callout)
            .foregroundStyle(ReadrPalette(theme: theme).ink)
            // Bug #224: a bare text-label `Button` is not auto-expanded
            // to 44 pt — its hit region collapses to the ~17 pt glyph
            // box. A >=44 pt tappable frame plus a rectangular content
            // shape meets the HIG touch-target minimum.
            .frame(minWidth: 44, minHeight: 44)
            .fixedSize(horizontal: true, vertical: false)
            .contentShape(Rectangle())
            .accessibilityIdentifier("searchCancelButton")
    }

    // MARK: - Testable behavior

    /// Clears the search query. Wired to the field's clear button; a
    /// static helper so the mutation is unit-testable without rendering.
    static func clear(_ viewModel: SearchViewModel) {
        viewModel.query = ""
    }
}
