// Readr's quiet progress footer, composed in each existing format host.
// Source: readr-ai/readr acfa21a ReaderView.scrollFooter/ReaderProgressTrack.
// VReader's progress binding, seek closure, discrete snapping and per-book
// page/time readout remain owned by the same host/store. Reading actions
// now live in ReaderTopChrome's native top/bottom toolbar groups.

import SwiftUI

/// Re-skinned bottom reader chrome (Feature #60 WI-6b). Composed inside
/// each paginated format container with that format's own `progress`
/// binding + `onSeek` closure.
struct ReaderBottomChrome: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    /// Visual-identity-v2 theme tokens for the active book.
    let theme: ReaderThemeV2
    /// Reading progress, 0...1. Two-way so the scrubber thumb tracks
    /// programmatic position changes (page turns) as well as drags.
    @Binding var progress: Double
    /// Called with the resolved (clamped + step-snapped) fraction when
    /// the user scrubs.
    let onSeek: (Double) -> Void
    /// Discrete seek granularity — e.g. PDF page count so the scrubber
    /// snaps to page boundaries. `nil` for continuous (TXT / MD / EPUB).
    var discreteSteps: Int? = nil
    /// Leading position label under the scrubber (e.g. "Page 3" or
    /// "45%"). Format-supplied — the design's "Page N" is one instance.
    let leadingLabel: String
    /// Trailing PAGES readout (e.g. "414 pages left in book",
    /// "Chapter 8 of 54", a percent) — the default readout. Feature #101:
    /// session time no longer lives here; it moved inside the time readout.
    let trailingLabel: String

    /// Feature #101: the combined time readout
    /// ("12m read · 6h 40m total"). nil until session time accrues and the
    /// book totals attach — the trailing label pins the pages readout and
    /// the tap is inert.
    var timeTrailingLabel: String? = nil

    /// Feature #101: the book key + per-book settings base URL for the
    /// persisted readout choice. nil (previews / non-book surfaces)
    /// disables persistence — the choice is session-local.
    var bookFingerprintKey: String? = nil
    var perBookBaseURL: URL? = nil
    var overlaysPDF = false
    /// Row height plus its padding above the native bar (see `body`).
    static let reservedHeight: CGFloat = 44 + 8

    /// The room a text keeps clear under its last line. Pages keep the same room in both reading
    /// interfaces, so changing the interface does not move a book's pages; only a scrolling text
    /// has to rise above Yuedu's taller bars.
    static func reservedHeight(for kit: ReaderInterfaceKit, layout: EPUBLayoutPreference?) -> CGFloat {
        kit == .yuedu && layout != .paged ? DSLayout.readerModernBarReserve : reservedHeight
    }

    /// Feature #101: the current readout. Seeded from the persisted
    /// per-book choice on appear; toggled by tapping the trailing label.
    @State private var metricsReadout: ReaderMetricsReadout = .pages

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.readrNativeChromeOwnsSafeArea) private var nativeChromeOwnsSafeArea
    @Environment(\.readerFloatingBars) private var floatingBars
    @Environment(\.readerInterfaceKit) private var interfaceKit
    /// A glass capsule over scrolling text. PDF draws its own surface under this row.
    private var floats: Bool { floatingBars.float && !overlaysPDF }

    var body: some View {
        if interfaceKit == .yuedu {
            // Yuedu's bar belongs to the reader, not to one format, so it is drawn there.
            Color.clear.frame(height: 0)
                .preference(key: ReaderProgressFeedKey.self, value: progressFeed)
        } else {
            footer
        }
    }

    private var progressFeed: ReaderProgressFeed {
        ReaderProgressFeed(progress: progress, discreteSteps: discreteSteps,
            caption: leadingLabel == trailingLabel || trailingLabel.isEmpty
                ? leadingLabel : "\(leadingLabel) \u{00b7} \(trailingLabel)",
            seek: { value in
                let resolved = ReadingProgressBar.resolveSeekValue(value, discreteSteps: discreteSteps)
                progress = resolved
                onSeek(resolved)
            })
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 0) {
                        scrubber
                        positionLabels
                    }
                } else {
                    HStack(spacing: 14) {
                        scrubber
                        positionLabels
                    }
                }
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 44)
            .modifier(ReaderFooterGlass(isOn: floats))
            // The native navigation container owns the safe area even
            // when a wide window has no bottom toolbar. Do not add its
            // home-indicator inset a second time to the progress strip.
            // Standalone hosts retain the old window-inset fallback.
            .padding(.bottom, overlaysPDF ? 0 : nativeChromeOwnsSafeArea
                     ? 8 : max(ReaderSafeAreaResolver.windowSafeAreaBottom, 8))
            .background(chromeBackground)
            .overlay(alignment: .top) {
                if !overlaysPDF && !floats { palette.line.frame(height: 0.5) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("readrReaderProgressFooter")
        }
    }

    // MARK: - Background

    /// Chrome surface: the theme `chrome` token, or a dark scrim over a
    /// Photo-theme background image so the chrome stays legible.
    private var chromeBackground: Color {
        if overlaysPDF || floats { return .clear }
        return theme.usesBackgroundImage
            ? Color.black.opacity(0.55)
            : palette.canvas
    }

    // MARK: - Scrubber + labels

    private var scrubber: some View {
        ReaderScrubber(theme: theme, progress: $progress, onSeek: onSeek, discreteSteps: discreteSteps)
            .frame(minWidth: 44)
    }

    /// Coalesce identical display text without changing the supplied metrics.
    private var secondaryLabel: String {
        metricsReadout.displayLabel(
            pages: trailingLabel, time: timeTrailingLabel)
    }

    private var positionLabels: some View {
        Button {
            let next = metricsReadout.toggled(
                hasTimeReadout: timeTrailingLabel != nil)
            guard next != metricsReadout else { return }
            metricsReadout = next
            persistReadoutChoice(next)
        } label: {
            VStack(alignment: .trailing, spacing: 2) {
                Text(leadingLabel)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if secondaryLabel != leadingLabel {
                    Text(secondaryLabel)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .multilineTextAlignment(.trailing)
                }
            }
            .readrSans(11, relativeTo: .caption)
            .monospacedDigit()
            .foregroundStyle(palette.muted)
            .frame(minHeight: 44)
            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 190,
                   alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(MetricsReadoutButtonStyle(
            theme: theme, showsPressedFill: timeTrailingLabel != nil))
        .accessibilityIdentifier("readerMetricsReadout")
        .onAppear { resolvePersistedReadout() }
        .onChange(of: bookFingerprintKey) { resolvePersistedReadout() }
    }

    /// Feature #101: seeds `metricsReadout` from the book's persisted choice
    /// (pages when absent / unknown / non-book surface).
    private func resolvePersistedReadout() {
        guard let bookFingerprintKey, let perBookBaseURL else {
            metricsReadout = .pages
            return
        }
        metricsReadout = ReaderMetricsReadout.resolve(
            persisted: PerBookSettingsStore.settings(
                for: bookFingerprintKey, baseURL: perBookBaseURL
            )?.metricsReadout)
    }

    /// Feature #101: persists the readout choice per book through the shared
    /// read-modify-write helper (Gate-2 M2 — never hand-merge the JSON).
    private func persistReadoutChoice(_ readout: ReaderMetricsReadout) {
        guard let bookFingerprintKey, let perBookBaseURL else { return }
        try? PerBookSettingsStore.update(
            for: bookFingerprintKey, baseURL: perBookBaseURL
        ) { $0.metricsReadout = readout.rawValue }
    }

    // MARK: - Per-button mapping

    /// Toolbar notification posted on tap. `ReaderContainerView`
    /// observes all four and presents the matching sheet/panel.
    static func notification(for button: ReaderBottomChromeButton) -> Notification.Name {
        switch button {
        case .contents: return .readerOpenContents
        case .notes:    return .readerOpenNotes
        case .display:  return .readerOpenDisplay
        case .ai:       return .readerOpenAI
        }
    }


}

private struct ReaderFooterGlass: ViewModifier {
    let isOn: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if isOn {
            content
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.horizontal, 10)
        } else {
            content
        }
    }
}

private struct ReadrNativeChromeOwnsSafeAreaKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var readrNativeChromeOwnsSafeArea: Bool {
        get { self[ReadrNativeChromeOwnsSafeAreaKey.self] }
        set { self[ReadrNativeChromeOwnsSafeAreaKey.self] = newValue }
    }
}

// (Feature #60 WI-6b `ReaderScrubber` and `ReaderToolbarActionObservers`
// moved to their own files for the ~300-line budget — see
// ReaderScrubber.swift / ReaderToolbarActionObservers.swift.)

/// Feature #101: the design's pressed state — a subtle rounded fill behind
/// the trailing label while the finger is down (RTMetricsLine `pressed`).
/// `showsPressedFill` is false while the tap is inert (no time readout) so
/// the pinned-pages state gives no pressed flash (Gate-4 r1 Medium).
private struct MetricsReadoutButtonStyle: ButtonStyle {
    let theme: ReaderThemeV2
    let showsPressedFill: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(
                RoundedRectangle(cornerRadius: 7).fill(
                    configuration.isPressed && showsPressedFill
                        ? (theme.isDark
                            ? Color.white.opacity(0.08)
                            : Color.black.opacity(0.06))
                        : Color.clear
                )
            )
            .padding(.horizontal, -6)
            .padding(.vertical, -1)
    }
}
