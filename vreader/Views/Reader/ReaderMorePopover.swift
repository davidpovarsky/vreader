// Purpose: Feature #60 WI-6c / Feature #56 WI-8 — the reader More-menu
// popover. An anchored popover from the `⋯` button in
// `ReaderTopChrome`, replacing the WI-6b interim wiring (`⋯` →
// settings sheet). Rows split by a hairline divider: Read aloud /
// Auto-turn pages / Bilingual mode (3-way Off / On / Unavailable) /
// (Re-translate chapter — conditional on bilingual on) | Book details
// / Share book / Export annotations.
//
// Layout pinned to the committed design bundle:
// `dev-docs/designs/vreader-fidelity-v1/project/vreader-more.jsx`
// (`MorePopover`) and `design-notes/reader-search-and-more-menu.md`
// §2 (width 268, radius 16, notch pointing to the trigger, per-theme
// rendering for all 5 themes). The bilingual row's 3-way presentation
// is `design-notes/feature-60-followups.md` §2.3; the re-translate
// row is `design-notes/needs-design-issues.md` §#864.
//
// Row identity, ordering, divider placement, labels, icons, toggle vs
// tap, sub-detail text, and notification routing all live in
// `ReaderMoreMenuRow` so the design contract is unit-testable without
// a SwiftUI render path. The notch / toggle / observer-modifier
// helpers live in `ReaderMorePopoverParts.swift`. This file is purely
// presentational — taps post `ReaderMoreMenuRow.notification`;
// `ReaderContainerView` observes them.
//
// @coordinates-with: ReaderMoreMenuRow.swift, ReaderMorePopoverParts.swift,
//   ReaderTopChrome.swift, ReaderThemeV2.swift,
//   ReaderContainerView+Sheets.swift, ReaderNotifications.swift,
//   BilingualReadingViewModel.swift

#if canImport(UIKit)
import SwiftUI

/// Anchored More-menu popover (Feature #60 WI-6c, Feature #56 WI-8).
/// Composed in `ReaderContainerView`'s chrome overlay above
/// `ReaderTopChrome`. The view owns no state — TTS / auto-turn /
/// bilingual state is passed in, and every tap is funnelled through a
/// posted notification + the `onClose` callback.
struct ReaderMorePopover: View {
    @Environment(\.layoutDirection) private var layoutDirection
    /// Visual-identity-v2 theme tokens for the active book.
    let theme: ReaderThemeV2
    /// Whether read-aloud is currently speaking — drives the Read
    /// aloud row's active tint + sub-detail.
    let ttsPlaying: Bool
    /// Whether auto-page-turn is enabled — drives the Auto-turn row's
    /// toggle position, active tint, and sub-detail.
    let autoTurnOn: Bool
    /// Auto-turn interval in seconds — rendered in the Auto-turn
    /// sub-detail ("Every Ns") when the toggle is on.
    let autoTurnInterval: Double
    /// The active book format's capability set, used to gate rows
    /// whose backing action would be a no-op for this format.
    /// Bug #176 / GH #602: the `Read aloud` row is dropped when the
    /// format excludes `.tts` (AZW3 / MOBI) — otherwise the menu
    /// surfaces a silent dead-end control. `nil` keeps every row, for
    /// previews / tests / legacy call sites (see
    /// `ReaderMoreMenuRow.visibleRows(for:bilingualOn:)`).
    let formatCapabilities: FormatCapabilities?
    /// Feature #56 WI-8: bilingual presentation for the active book.
    /// Drives the bilingual row's 3-way `TrailingControl`
    /// (off-toggle / on-toggle / no-toggle) and the conditional
    /// re-translate row's visibility. Defaults to `.off` for legacy
    /// callers; production wires this via
    /// `BilingualReadingViewModel.isEnabled` (plus a feature-flag /
    /// AI-provider availability check for `.unavailable`).
    let bilingualState: BilingualRowState
    /// Feature #99 WI-3: display context for the bilingual cluster's
    /// settings row sub-line. Presentation-only pass-through — the
    /// container builds it (Gate-2 H2 seam). nil renders no sub-line.
    let bilingualContext: ReaderMoreMenuBilingualContext?
    /// Feature #99 WI-3: the open book's fingerprint key, attached to
    /// every row-tap notification's userInfo so keyed observers (the
    /// `.readerMoreTranslationSettings` contract) can filter. nil
    /// (previews / legacy tests) posts no payload.
    let bookFingerprintKey: String?
    /// Feature #99 WI-4: the open book's title — rides the
    /// `.readerMoreTranslationSettings` payload so the edit sheet's
    /// context strip can name the book without a host-side lookup.
    let bookTitle: String?
    let readerToken: UUID?
    /// Top inset (points) at which the popover floats — passed from
    /// the host so the popover clears the top chrome. The design's
    /// `top: 92` baseline is for the prototype's fixed-height chrome;
    /// the production chrome height varies with the Dynamic Island
    /// inset, so the host computes it.
    let topInset: CGFloat
    var isNativePresentation: Bool = false
    var isPDF: Bool = false
    @AppStorage(ReadrPDFPreferences.progressKey) private var showsPDFProgress = false
    @State private var measuredContentHeight: CGFloat = 420
    /// Called when the user dismisses the popover — backdrop tap or
    /// after any row tap. The host clears its presentation flag.
    let onClose: () -> Void
    /// Native hosts may defer this exact notification until completed dismissal.
    /// Nil preserves the original legacy post-then-close behavior.
    let onSelectNotification: ((Notification) -> Void)?

    /// Design popover width (`vreader-more.jsx`: `width: 268`).
    private let popoverWidth: CGFloat = 300
    /// Edge length of the design's rotated-square notch
    /// (`vreader-more.jsx`: `width: 12, height: 12`).
    private let notchSize: CGFloat = 12

    /// Backward-compatible initializer used by previews / older tests
    /// that don't pass a bilingual state. Defaults the bilingual row
    /// to its `.off` presentation (toggle off, "Translate inline"
    /// sub-detail, no re-translate row).
    init(
        theme: ReaderThemeV2,
        ttsPlaying: Bool,
        autoTurnOn: Bool,
        autoTurnInterval: Double,
        formatCapabilities: FormatCapabilities?,
        bilingualState: BilingualRowState = .off,
        bilingualContext: ReaderMoreMenuBilingualContext? = nil,
        bookFingerprintKey: String? = nil,
        bookTitle: String? = nil,
        readerToken: UUID? = nil,
        topInset: CGFloat,
        isNativePresentation: Bool = false,
        isPDF: Bool = false,
        onSelectNotification: ((Notification) -> Void)? = nil,
        onClose: @escaping () -> Void
    ) {
        self.theme = theme
        self.ttsPlaying = ttsPlaying
        self.autoTurnOn = autoTurnOn
        self.autoTurnInterval = autoTurnInterval
        self.formatCapabilities = formatCapabilities
        self.bilingualContext = bilingualContext
        self.bookFingerprintKey = bookFingerprintKey
        self.bookTitle = bookTitle
        self.readerToken = readerToken
        self.bilingualState = bilingualState
        self.topInset = topInset
        self.isNativePresentation = isNativePresentation
        self.isPDF = isPDF
        self.onSelectNotification = onSelectNotification
        self.onClose = onClose
    }

    var body: some View {
        if isNativePresentation {
            ScrollView {
                popoverCard
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        measuredContentHeight = $0
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: popoverWidth)
            .frame(height: min(580, max(76, measuredContentHeight)))
            .background(popoverBackground)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("readerMorePopover")
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, onClose)
        } else {
            legacyOverlay
        }
    }

    private var legacyOverlay: some View {
        GeometryReader { geometry in
        ZStack(alignment: .topTrailing) {
            // Dim backdrop — near-transparent fill, taps anywhere
            // outside the card close the popover. Matches the design's
            // full-bleed `onClick={onClose}` layer.
            Color.black.opacity(0.001)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)
                .accessibilityIdentifier("readerMorePopoverBackdrop")

            ViewThatFits(in: .vertical) {
                popoverCard.fixedSize(horizontal: false, vertical: true)
                ScrollView { popoverCard }
            }
                .frame(width: min(popoverWidth, max(0, geometry.size.width - 28)))
                .frame(maxHeight: max(44, geometry.size.height - topInset - 14), alignment: .top)
                .padding(.top, topInset)
                .padding(.trailing, 14)
        }
        // Keep the container identity from replacing its action-row IDs.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readerMorePopover")
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        }
    }

    // MARK: - Popover card

    /// Whether bilingual mode is currently on for the active book —
    /// derived from `bilingualState`. Used to filter the conditional
    /// `reTranslateChapter` row in `resolvedRows`.
    private var bilingualOn: Bool {
        if case .on = bilingualState { return true }
        return false
    }

    /// The rows this popover renders — capability-gated for the active
    /// format and bilingual-gated for the re-translate row. Exposed
    /// (not `private`) so wiring tests can prove the popover actually
    /// consults its inputs rather than rendering
    /// `ReaderMoreMenuRow.allCases` unconditionally.
    var resolvedRows: [ReaderMoreMenuRow] {
        ReaderMoreMenuRow.visibleRows(
            for: formatCapabilities,
            bilingualOn: bilingualOn
        )
    }

    private struct MenuEntry: View {
        let menu: ReaderMorePopover
        let row: ReaderMoreMenuRow
        let includesSettings: Bool
        let drawsDivider: Bool

        var body: some View {
            VStack(spacing: 0) {
                if row == .bilingual && includesSettings {
                    menu.bilingualClusterGroup
                } else {
                    menu.rowButton(row)
                }
                if drawsDivider { menu.divider }
            }
        }
    }

    private var popoverCard: some View {
        // Filter capability-gated rows (e.g. drop `Read aloud` for a
        // format without a wired TTS path — PDF) and gate the
        // re-translate row on bilingual on/off before rendering. The
        // divider follows the runtime cluster boundary — last visible
        // bilingual-cluster row, falling back defensively if both
        // are filtered out.
        let rows = resolvedRows
        let anchor = ReaderMoreMenuRow.dividerAnchor(in: rows)
        let dividerAnchor = anchor == .translationSettings ? .bilingual : anchor
        return VStack(spacing: 0) {
            if isPDF {
                Toggle(isOn: $showsPDFProgress) {
                    Label("Reading progress", systemImage: "slider.horizontal.3")
                        .readrSans(14)
                        .foregroundStyle(ReadrPalette(theme: theme).ink)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: ReadrDesign.minimumTarget)
                .tint(ReadrPalette(theme: theme).iris)
                .accessibilityIdentifier("readerPDFProgressButton")
                divider
            }
            // Keep one concrete child per identity. Copying the nested
            // conditional tuple in ForEach crashed before the first PDF
            // action could render on iPadOS 27.
            ForEach(rows.filter { $0 != .translationSettings }, id: \.self) { row in
                MenuEntry(menu: self, row: row,
                          includesSettings: rows.contains(.translationSettings),
                          drawsDivider: dividerAnchor == row)
            }
        }
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(popoverBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(isNativePresentation ? Color.clear : ReadrPalette(theme: theme).line, lineWidth: 1)
        )
        // Notch behind the card: a rotated square whose top half pokes
        // above the card edge as the pointer; the card's own surface +
        // border cover its bottom half, so the only visible notch
        // edges are the two pointing up — matching the design's
        // two-sided hairline (`box-shadow: -1px -1px`).
        .background(alignment: .topTrailing) { if !isNativePresentation { notch } }
        .shadow(color: .black.opacity(isNativePresentation ? 0 : 0.14), radius: 14, x: 0, y: 6)
    }

    /// The rotated-square notch that points up toward the `⋯` trigger.
    /// `vreader-more.jsx`: a 12×12 square, `transform: rotate(45deg)`,
    /// `top: -6, right: 24`.
    private var notch: some View {
        Rectangle()
            .fill(popoverBackground)
            .overlay(
                Rectangle().stroke(ReadrPalette(theme: theme).line, lineWidth: 1)
            )
            .frame(width: notchSize, height: notchSize)
            .rotationEffect(.degrees(45))
            // `right: 24` from the card's trailing edge to the notch
            // center; the rotated square is `notchSize` wide, so its
            // leading offset is 24 − notchSize/2 from the trailing
            // inset. `top: -6` lifts it half-out of the card.
            .offset(x: (layoutDirection == .rightToLeft ? 1 : -1) * (24 - notchSize / 2), y: -6)
            .allowsHitTesting(false)
    }

    private var divider: some View {
        ReadrPalette(theme: theme).line
            .frame(height: 1)
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
    }

    // MARK: - Theme-aware surface

    /// Popover surface fill. The design ships hardcoded `#2a2724`
    /// (dark / OLED family) / `#fcf8f0` (Paper / Sepia family) for the
    /// popover surface, distinct from the reader chrome tint so the
    /// popover reads as a floating element. The Photo theme uses a
    /// translucent dark fill (`rgba(20,16,12,0.92)`, design note §2)
    /// so the popover stays legible over an arbitrary background
    /// image without depending on a backdrop blur.
    private var popoverBackground: Color {
        ReadrPalette(theme: theme).elevated
    }
}
#endif
