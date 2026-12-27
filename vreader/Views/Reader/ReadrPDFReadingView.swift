#if canImport(UIKit)
import SwiftUI
import UIKit

/// The existing TXT/TextKit surfaces display one verified original PDF page at
/// a time. The host keeps the original PDFView mounted behind this presentation.
struct ReadrPDFReadingView: View {
    @Bindable var session: ReadrPDFReadingSession
    let source: ReadrPDFPageSource
    let connection: ReadrPDFViewConnection
    let settingsStore: ReaderSettingsStore?
    let records: [HighlightRecord]
    let readerToken: UUID?
    let onTurn: (Bool) -> Void
    let onSelection: (TextSelectionInfo, UUID, ReadrPDFPageSource) -> Void
    let onShowOriginal: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var render: Render?
    @State private var projection = ReadrPDFReflowHighlights()
    @State private var projectionPreparation = ReadrPDFPreparation()
    @State private var scrollDelegate = ReadrPDFTextPositionDelegate()

    private struct Render {
        let key: String
        let attributed: NSAttributedString
        let config: TXTViewConfig
    }
    private var theme: ReaderThemeV2 { settingsStore?.theme ?? .paper }
    private var config: TXTViewConfig { settingsStore?.txtViewConfig ?? TXTViewConfig() }
    private var layout: EPUBLayoutPreference { settingsStore?.epubLayout ?? .scroll }
    private var styleKey: String {
        "\(source.id):\(theme.rawValue):\(config.fontSize):\(config.fontName ?? ""):\(config.lineSpacing):\(config.letterSpacing):\(typeSize)"
    }

    var body: some View {
        VStack(spacing: 0) {
            if let status = session.status {
                Text(status).readrSans(11, relativeTo: .caption)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .accessibilityIdentifier("pdfNavigationStatus")
            }
            if !source.hasReadableText {
                noText
            } else if let render {
                pageContent(render)
            } else {
                ProgressView("Preparing reading view…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if projection.unmappedCount > 0 {
                Button("Some annotations are available on Original pages", action: onShowOriginal)
                    .readrSans(11, relativeTo: .caption).frame(minHeight: 44)
                    .accessibilityIdentifier("pdfReadingUnmappedAnnotations")
            }
            pageControls
        }
        .background(ReadrPalette(theme: theme).paper)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pdfReadingView")
        .task(id: styleKey) {
            let key = styleKey
            let config = config
            let text = source.text
            let built = await Task.detached(priority: .userInitiated) {
                TXTAttributedStringBuilder.buildSendable(text: text, config: config)
            }.value
            guard !Task.isCancelled, session.source?.id == source.id else { return }
            render = Render(key: key, attributed: built.value, config: config)
        }
        .onAppear {
            scrollDelegate.onPosition = { [weak session] offset in
                session?.updateOffset(offset, sourceID: source.id)
            }
            updateProjection()
        }
        .onDisappear { scrollDelegate.onPosition = nil; projectionPreparation.cancel() }
        .onChange(of: records) { _, _ in updateProjection() }
        .onChange(of: connection.generation) { _, _ in updateProjection() }
    }

    @ViewBuilder
    private func pageContent(_ render: Render) -> some View {
        if layout == .paged { pagedContent(render) }
        else { scrollingContent(render) }
    }

    private func scrollingContent(_ render: Render) -> some View {
        TXTTextViewBridge(text: source.text, attributedText: render.attributed,
            config: render.config, restoreOffset: session.offsetUTF16,
            scrollToOffset: nil, snapToTop: true,
            highlightRange: session.searchRange, highlightNonce: session.navigationNonce,
            persistedHighlights: projection.painted, persistedHighlightLookup: projection.lookup,
            onTemporaryHighlightCleared: { session.clearTemporaryHighlight() },
            delegate: scrollDelegate,
            bilingualSegmentMap: .identity(sourceLength: source.lengthUTF16), layout: .scroll,
            sourceDocumentOffsetUTF16: nil, readerToken: readerToken,
            allowsTextSelection: connection.capabilities.canSelectText,
            onSelectionRequest: { onSelection($0, $1, source) })
            // A new command/style restores the exact current page-local source
            // anchor once. Expiring paint must not re-arm a stale scroll target.
            .id("\(render.key):\(session.navigationNonce)")
            .accessibilityIdentifier("pdfReadingText")
    }

    private func pagedContent(_ render: Render) -> some View {
        GeometryReader { proxy in
            let columns = ReadrPageSpread.columns(requested: settingsStore?.prefersFacingPages ?? false,
                layout: layout, width: proxy.size.width)
            let viewport = CGSize(
                width: ReadrPageSpread.textWidth(available: proxy.size.width,
                    columns: columns, fontSize: render.config.fontSize),
                height: max(1, proxy.size.height - ReadrPageSpread.topInset(columns: columns)
                    - ReadrPageSpread.bottomInset(columns: columns)))
            NativeTextPagedView(navigator: session.navigator, fullText: source.text,
                fullAttributedText: render.attributed, config: render.config,
                currentPage: session.pagedCurrentPage,
                pageTurnAnimation: settingsStore?.pageTurnAnimation ?? .none,
                layout: .paged, columns: columns, theme: theme,
                bilingualSegmentMap: .identity(sourceLength: source.lengthUTF16),
                persistedHighlights: projection.painted, highlightLookup: projection.lookup,
                temporaryHighlight: session.searchRange, highlightNonce: session.navigationNonce,
                onTemporaryHighlightCleared: { session.clearTemporaryHighlight() },
                sourceDocumentOffsetUTF16: nil, readerToken: readerToken,
                allowsTextSelection: connection.capabilities.canSelectText,
                onSelectionRequest: { onSelection($0, $1, source) })
                .onAppear { paginate(render, viewport: viewport, columns: columns) }
                .onChange(of: viewport) { _, size in paginate(render, viewport: size, columns: columns) }
                .onChange(of: render.key) { _, _ in paginate(render, viewport: viewport, columns: columns) }
                .onChange(of: columns) { _, count in paginate(render, viewport: viewport, columns: count) }
        }
    }

    private func paginate(_ render: Render, viewport: CGSize, columns: Int) {
        session.repaginate(attributedText: render.attributed, viewportSize: viewport,
            columns: columns, sourceID: source.id)
    }

    private var noText: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "doc.richtext").font(.title).accessibilityHidden(true)
            Text("No readable text on this page").readrSerif(18, relativeTo: .headline)
            Button("Show Original Pages", action: onShowOriginal)
                .frame(minHeight: 44).accessibilityIdentifier("pdfReadingShowOriginalButton")
            Spacer()
        }
        .multilineTextAlignment(.center).padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain).accessibilityIdentifier("pdfReadingNoText")
    }

    private var pageControls: some View {
        HStack(spacing: 12) {
            Button { onTurn(false) } label: {
                Image(systemName: "chevron.backward").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Previous page").accessibilityIdentifier("pdfReadingPreviousPage")
            .disabled(source.pageIndex == 0 && (layout != .paged || (session.navigator.visiblePageIndices.first ?? 0) == 0))
            Spacer(minLength: 0)
            Text("PDF page \(source.pageIndex + 1) of \(session.totalPDFPages)")
                .readrSans(11, relativeTo: .caption).monospacedDigit()
                .accessibilityIdentifier("pdfReadingPageLabel")
            Spacer(minLength: 0)
            Button { onTurn(true) } label: {
                Image(systemName: "chevron.forward").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Next page").accessibilityIdentifier("pdfReadingNextPage")
            .disabled(source.pageIndex >= session.totalPDFPages - 1 && (layout != .paged || session.navigator.isOnLastSpread))
        }
        .buttonStyle(.plain).foregroundStyle(ReadrPalette(theme: theme).muted)
        .padding(.horizontal, 12)
        .overlay(alignment: .top) { ReadrPalette(theme: theme).line.frame(height: 0.5) }
    }

    private func updateProjection() {
        projectionPreparation.cancel()
        projection = ReadrPDFReflowHighlights()
        guard records.contains(where: { $0.locator.page == source.pageIndex }),
              let page = source.originalPage(in: connection) else { return }
        if let model = source.preparedModel(for: page) {
            projection = ReadrPDFPageGeometry.withModel(model, on: page) {
                ReadrPDFReflowHighlights.project(records, source: source, connection: connection)
            }
        } else {
            projectionPreparation.run(index: source.pageIndex, connection: connection) { live in
                guard session.source?.id == source.id, live === page else { return }
                projection = ReadrPDFReflowHighlights.project(records, source: source, connection: connection)
            }
        }
    }
}

@MainActor
final class ReadrPDFTextPositionDelegate: TXTTextViewBridgeDelegate {
    var onPosition: ((Int) -> Void)?
    func selectionDidChange(utf16Range: UTF16Range) {}
    func scrollPositionDidChange(topCharOffsetUTF16: Int) { onPosition?(topCharOffsetUTF16) }
}
#endif
