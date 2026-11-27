// Purpose: Feature #56 WI-14 — the cancel-confirmation alert shown when
// the user taps "Cancel translation" in the status sheet. The text
// disabuses the user — already-translated chapters stay cached.
//
// Pinned to `dev-docs/designs/vreader-fidelity-v1/project/vreader-translate-book.jsx`
// (`TranslateCancelAlert`).
//
// @coordinates-with: BookTranslationViewModel.swift,
//   BookTranslationProgress.swift, ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/vreader-translate-book.jsx`

#if canImport(UIKit)
import SwiftUI

/// Confirmation alert presented when the user taps "Cancel translation"
/// in the status sheet. Reassures the user that finished chapters remain
/// cached and resumable.
struct TranslateCancelAlert: View {

    /// Progress snapshot at cancel time — used for "{done} of {total}".
    let progress: BookTranslationProgress
    let theme: ReaderThemeV2

    /// "Keep translating" — VM dismisses the alert, job keeps running.
    let onKeep: () -> Void
    /// "Cancel translation" — VM tells the coordinator to stop.
    let onConfirm: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
                .onTapGesture(perform: onKeep)
            VStack(spacing: 0) {
                heading
                Divider().overlay(ReadrPalette(theme: theme).line)
                buttons
            }
            .frame(maxWidth: 340)
            .background(alertBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(color: .black.opacity(0.40), radius: 25, y: 16)
            .padding(18)
        }
        .accessibilityIdentifier("translateCancelAlert")
    }

    private var heading: some View {
        VStack(spacing: 8) {
            Text("Cancel translation?")
                .readrSerif(20, weight: .semibold, relativeTo: .title3)
                .foregroundStyle(ReadrPalette(theme: theme).ink)
                .multilineTextAlignment(.center)
            Text(bodyAttributed)
                .readrSans(12.5)
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }

    private var bodyAttributed: AttributedString {
        var attr = AttributedString("")
        var bold1 = AttributedString("\(progress.completed) of \(progress.total)")
        bold1.inlinePresentationIntent = .stronglyEmphasized
        bold1.foregroundColor = ReadrPalette(theme: theme).ink
        attr.append(bold1)
        attr.append(AttributedString(" chapters are already translated and will "))
        var bold2 = AttributedString("stay cached")
        bold2.inlinePresentationIntent = .stronglyEmphasized
        bold2.foregroundColor = ReadrPalette(theme: theme).ink
        attr.append(bold2)
        attr.append(AttributedString(" \u{2014} you can resume from where you stopped any time."))
        return attr
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            Button("Keep translating", action: onKeep)
                .readrSans(15)
                .foregroundStyle(ReadrPalette(theme: theme).iris)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .accessibilityIdentifier("translateCancelAlertKeep")
            Rectangle()
                .fill(ReadrPalette(theme: theme).line)
                .frame(width: 0.5)
            Button("Cancel translation", action: onConfirm)
                .readrSans(15, weight: .bold)
                .foregroundStyle(ReadrPalette(theme: theme).danger)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .accessibilityIdentifier("translateCancelAlertConfirm")
        }
    }

    private var alertBackground: Color {
        ReadrPalette(theme: theme).paper
    }
}
#endif
