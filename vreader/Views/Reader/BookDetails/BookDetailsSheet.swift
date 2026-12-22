// Purpose: Feature #61 — the reader Book Details sheet (stacked
// layout). A half-sheet reached from the reader More-menu's "Book
// details" row, replacing the feature-#60 WI-6c settings-panel interim.
// Renders the book's cover, title, author, collection tags, a metadata
// card (format / size / pages / fingerprint / location) and an actions
// card (replace cover / share book / export annotations).
//
// Readr styling retains the existing stacked details composition.
// Out of scope (plan §2):
//  - the "split" (cover-left) layout — a Tweak, not the canonical surface;
//  - the "remoteOnly" state — the reader only opens local readable books;
//  - the "missing cover" dashed placeholder — `BookCoverArtView` always
//    renders a generative typographic fallback, so a coverless state is
//    unreachable here. `hasCover` only switches the cover action's label.
//
// WI-3 shipped the rendered surface + the More-menu route. WI-4 wires
// the actions: the cover pencil + "Replace/Add cover…" row drive the
// shared `CoverPickCoordinator`; the title-bar Share button + "Share
// book…" row + the Location row's reveal mini-action present the system
// share sheet for the book file; the Fingerprint row's copy mini-action
// writes the full key to the pasteboard; "Export annotations…" routes
// to the annotations panel (via `onExportAnnotations`, the same
// destination the More-menu's Export row uses).
//
// @coordinates-with: BookDetailsViewModel.swift, BookDetailsMetadataRow.swift,
//   BookDetailsActionRow.swift, BookDetailsTagFlow.swift, ReaderSheetChrome.swift,
//   ReaderThemeV2.swift, BookCoverArtView.swift, CustomCoverStore.swift,
//   CoverPickCoordinator.swift, ShareSheet.swift, ReaderTypography.swift

#if canImport(UIKit)
import SwiftUI

/// The reader Book Details half-sheet — stacked layout.
struct BookDetailsSheet: View {
    var palette: ReadrPalette { ReadrPalette(theme: theme) }
    let book: LibraryBookItem
    /// Visual-identity-v2 theme tokens for the sheet surface.
    let theme: ReaderThemeV2
    /// Drives the cover-replace PhotosPicker flow (feature #61 WI-2).
    /// Owned by `ReaderContainerView` so the pick survives sheet
    /// dismiss / re-present, and its `coverVersion` refreshes the cover.
    let coverPickCoordinator: CoverPickCoordinator
    /// Routes "Export annotations…" to the host — the reader opens the
    /// annotations panel on its Highlights tab (the export affordance
    /// lives there; no separate export sheet — same as the More-menu).
    let onExportAnnotations: () -> Void
    /// Feature #56 WI-14 — optional translate-book host. When `nil`, the
    /// Actions card omits the "Translate entire book…" row entirely.
    /// Hosted from `ReaderContainerView+Sheets.swift` so a single VM
    /// + coordinator pair survives sheet dismiss / re-present and tracks
    /// the same book consistently across the library card and reader.
    var translateBookViewModel: BookTranslationViewModel? = nil
    /// Source text + target language hooks for the translate-book flow.
    /// Injected by the host so this sheet remains decoupled from the
    /// per-format text providers. Provider config is resolved fresh at
    /// confirm time by `BookDetailsSheet+Translate` — no need to thread
    /// a stale snapshot.
    var translateBookTextProvider: (any ChapterTextProviding)? = nil
    var translateBookTargetLanguage: String = BookTranslationLanguage.target(chosen: nil)

    /// Feature #101 WI-2b — the Reading time group's persisted inputs,
    /// fetched by the host when the sheet presents. `nil` (fetch still in
    /// flight, or no persistence injected) hides the section.
    var readingTimeStats: BookReadingTimeStats? = nil
    /// The live session display mirrored off `.readerSessionTimeDidChange`
    /// by the host (book-keyed). nil/empty → the row shows "—".
    var liveSessionDisplay: String? = nil

    /// Presents the system share sheet for the book file — driven by
    /// the title-bar Share button, the "Share book…" action row, and
    /// the Location row's reveal mini-action. `internal` so the
    /// `+Actions.swift` action router can drive it.
    @AppStorage(AsufaTransfer.key) private var actionsEnabled = false
    @State private var shareDocument = false
    @State var showShareSheet = false
    /// Hanlin's settings, when translation has no model yet or the user wants another.
    @State var showsAISettings = false

    /// Display projection of the book — a cheap pure struct (WI-1).
    /// `internal` so `+Actions.swift` can read `fingerprintFull`.
    var viewModel: BookDetailsViewModel { BookDetailsViewModel(book: book) }

    /// Manual covers live outside the immutable book projection.
    /// Track the same version and decodable image used by the artwork.
    private var hasCoverForActions: Bool {
        _ = coverPickCoordinator.coverVersion
        return CustomCoverStore.loadCover(for: book.fingerprintKey) != nil || viewModel.hasCover
    }

    // MARK: - Composed rows (testing surface)

    /// The Metadata card's rows, in design order. The Pages row is
    /// omitted when the book has no usable page count (plan Risk 1).
    /// Exposed (not `private`) so `BookDetailsRouteTests` can pin the
    /// composition without a SwiftUI render path.
    var metadataRows: [BookDetailsMetadataRow.Model] {
        var rows: [BookDetailsMetadataRow.Model] = [
            .init(label: String(localized: "Format"), value: viewModel.formatDisplay, accessory: nil),
            .init(label: String(localized: "Size"), value: viewModel.fileSizeDisplay, accessory: nil),
        ]
        if let pages = viewModel.pagesDisplay {
            rows.append(.init(label: String(localized: "Pages"), value: pages, accessory: nil))
        }
        rows.append(.init(
            label: String(localized: "Fingerprint"), value: viewModel.fingerprintDisplay, accessory: .copy))
        rows.append(.init(
            label: String(localized: "Location"), value: viewModel.locationDisplay, accessory: .reveal))
        return rows
    }

    /// The Actions card's rows, in design order. The cover row's label
    /// tracks `hasCover`. Exposed for `BookDetailsActionsTests`. The
    /// `.translateBook` row is omitted when the host does not provide a
    /// translate VM (e.g. AI is not configured or the format has no
    /// chapter-text provider) — it lives at the top of the card when
    /// present, per the WI-14 design.
    var actionRows: [BookDetailsActionRow.Model] {
        var rows: [BookDetailsActionRow.Model] = []
        if translateBookViewModel != nil {
            rows.append(.init(
                kind: .translateBook, systemImage: "character.bubble",
                label: String(localized: "Translate entire book\u{2026}"),
                sublabel: String(localized: "Pre-translate every chapter to \(BookTranslationLanguage.displayName(forKey: translateBookTargetLanguage))")))
        }
        rows.append(.init(
            kind: .cover, systemImage: "pencil",
            label: hasCoverForActions ? String(localized: "Replace cover\u{2026}") : String(localized: "Add cover\u{2026}"),
            sublabel: nil))
        rows.append(.init(
            kind: .share, systemImage: "square.and.arrow.up",
            label: String(localized: "Share book\u{2026}"), sublabel: nil))
        rows.append(.init(
            kind: .exportAnnotations, systemImage: "arrow.down.doc",
            label: String(localized: "Export annotations\u{2026}"),
            sublabel: String(localized: "Markdown · JSON · \(AppBrand.name) JSON")))
        return rows
    }

    /// Feature #101 WI-2b: the Reading time card's rows, in design order
    /// (`RTBookDetailsRows`). Empty while the host's stats fetch is in
    /// flight — the section is omitted rather than flashing zeros.
    /// Exposed (not `private`) for the composition tests.
    var readingTimeRows: [BookReadingTimeRow.Model] {
        guard let readingTimeStats else { return [] }
        let model = BookReadingTimeModel.build(
            record: readingTimeStats.record,
            firstSessionDate: readingTimeStats.firstSessionDate,
            liveSessionDisplay: liveSessionDisplay
        )
        return [
            .init(label: String(localized: "Reading time"), sub: model.totalSub, value: model.totalValue),
            .init(label: String(localized: "This session"), sub: nil, value: model.thisSessionValue),
            .init(label: String(localized: "Average session"), sub: nil, value: model.averageSessionValue),
        ]
    }

    // MARK: - Body

    var body: some View {
        ReaderSheetChrome(theme: theme, title: String(localized: "Book details"), trailing: { shareButton }) {
            ScrollView {
                VStack(spacing: 22) {
                    header
                    section(label: String(localized: "Metadata")) { metadataCard }
                    if !readingTimeRows.isEmpty {
                        section(label: String(localized: "Reading time")) { readingTimeCard }
                    }
                    section(label: String(localized: "Actions")) { actionCard }
                    if actionsEnabled && book.canShare {
                        Button("iTorah Actions", systemImage: "bolt") { shareDocument = true }
                            .accessibilityIdentifier("asufaDocumentActions")
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 20)
                .padding(.bottom, 32)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bookDetailsSheet")
        .asufaTransfer(.document(book.resolvedFileURL), presented: $shareDocument)
        .coverPicker(coverPickCoordinator)
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(book: book)
        }
        // WI-14 — translate-book confirm / cancel / status overlays.
        // No-ops when no VM is wired (the rows above are also omitted).
        .modifier(TranslateBookOverlayModifier(
            bookTitle: viewModel.title, theme: theme, sheet: self))
    }

    // MARK: - Header

    /// Cover + title + author + tag chips, centered.
    private var header: some View {
        VStack(spacing: 16) {
            cover
            VStack(spacing: 6) {
                Text(viewModel.title)
                    .readrSerif(26, relativeTo: .title2)
                    .foregroundStyle(palette.ink)
                    .multilineTextAlignment(.center)
                Text(viewModel.author)
                    .readrSans(13, relativeTo: .callout)
                    .foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            if !viewModel.tags.isEmpty {
                tagRow
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// The 120×180 cover with the cover-swap affordance. Reads
    /// `coverVersion` so a successful swap re-renders the artwork.
    private var cover: some View {
        _ = coverPickCoordinator.coverVersion
        return BookCoverArtView(
            image: CustomCoverStore.loadCover(for: book.fingerprintKey),
            fingerprintKey: book.fingerprintKey,
            title: book.title,
            author: book.author,
            cornerRadius: ReadrDesign.coverRadius,
            previewSource: book.isReadable ? .local(format: book.format) : nil
        )
        .frame(width: 120, height: 180)
        .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 4)
        .overlay(alignment: .bottomTrailing) { coverSwapButton }
    }

    /// The cover's pencil affordance starts the
    /// shared cover-replace PhotosPicker flow.
    private var coverSwapButton: some View {
        Button { coverPickCoordinator.present(for: book) } label: {
            Image(systemName: "pencil")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.paper)
                .frame(width: 28, height: 28)
                .background(Circle().fill(palette.ink))
                .overlay(Circle().strokeBorder(palette.line, lineWidth: 1))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(2)
        .accessibilityLabel(hasCoverForActions ? "Replace cover" : "Add cover")
        .accessibilityIdentifier("bookDetailsCoverSwap")
    }

    /// The title-bar Share button — design `Sheet`'s `trailing` slot.
    /// Presents the system share sheet for the book file. The design's
    /// `Sheet` shows this in place of the default close button, so the
    /// sheet dismisses via swipe-down.
    private var shareButton: some View {
        Button { showShareSheet = true } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(palette.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Share book")
        .accessibilityIdentifier("bookDetailsShareButton")
    }

    /// Centered, wrapping collection-tag chips.
    private var tagRow: some View {
        BookDetailsTagFlow(spacing: 6, lineSpacing: 6) {
            ForEach(viewModel.tags, id: \.self) { tag in
                Text(tag)
                    .readrSans(11, weight: .medium, relativeTo: .caption)
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.elevated))
                    .overlay(Capsule().stroke(palette.line, lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity)
    }

    // Card rendering (`metadataCard`, `actionCard`, `section`,
    // `rowDivider`, `cardBackground`) lives in `BookDetailsSheet+Cards.swift`
    // so this file stays under the rule-50 ~300-line guideline.
}
#endif
