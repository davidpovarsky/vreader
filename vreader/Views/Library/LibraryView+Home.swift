// Readr Home: Continue Reading + the supplied screenshot's Recently Added shelf.
// All cards route through VReader's existing open/context-menu/cover contracts.
import SwiftUI

extension LibraryView {
    // HomeView keeps the source's 36pt rail gutters on iPhone as well as
    // iPad; the adaptive All Books grid has its own compact 20pt inset.
    var homeContentInset: CGFloat { 36 }

    var homeContent: some View {
        Group {
            if viewModel.isEmpty {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(spacing: 0) {
                            emptyState.fixedSize(horizontal: false, vertical: true)
                            if activeProvider == nil {
                                providerSetupCard
                                    .padding(.horizontal, 32)
                                    .padding(.top, 10)
                                    .padding(.bottom, 32)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if !homeContinueBooks.isEmpty {
                            ReadrLibraryShelf(title: "Continue Reading", count: homeContinueBooks.count,
                                              inset: homeContentInset, identifier: "continueReadingRail") {
                                ForEach(homeContinueBooks) { book in
                                    LibraryContinueCard(
                                        book: book, coverVersion: coverPickCoordinator.coverVersion,
                                        onOpen: openBook
                                    )
                                    .contextMenu { bookContextMenu(for: book) }
                                }
                            }
                        }
                        if activeProvider == nil {
                            providerSetupCard.padding(.horizontal, homeContentInset).padding(.vertical, 12)
                        }
                        ReadrLibraryShelf(title: "Recently Added", count: viewModel.books.count,
                                          inset: homeContentInset, identifier: "recentlyAddedRail") {
                            ForEach(recentBooks) { book in
                                Button { openBook(book) } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        BookCoverArtView(
                                            image: CustomCoverStore.loadCover(for: book.fingerprintKey),
                                            fingerprintKey: book.fingerprintKey,
                                            title: book.title, author: book.author,
                                            previewSource: book.isReadable ? .local(format: book.format) : nil
                                        )
                                        ReadrBookCaption(title: book.title, author: book.author, spacing: 8)
                                    }
                                    .frame(width: 150)
                                }
                                .buttonStyle(.plain)
                                .contextMenu { bookContextMenu(for: book) }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(AccessibilityFormatters.accessibleBookDescription(
                                    title: book.title, author: book.author, format: book.format,
                                    readingTimeSeconds: book.totalReadingSeconds
                                ))
                                .accessibilityHint("Double tap to open")
                                .accessibilityIdentifier("recentCard_\(book.fingerprintKey)")
                            }
                        }
                    }
                    .padding(.vertical, 12)
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readrHomeView")
    }

    private var homeContinueBooks: [LibraryBookItem] {
        viewModel.books.filter {
            ($0.lastOpenedAt != nil || $0.lastReadAt != nil) && $0.readingProgressState != .finished
        }.sorted {
            ($0.lastReadAt ?? $0.lastOpenedAt ?? .distantPast)
                > ($1.lastReadAt ?? $1.lastOpenedAt ?? .distantPast)
        }
    }

    private var recentBooks: [LibraryBookItem] {
        // Unlike upstream's newer "Not started yet", the supplied Home image
        // intentionally shows Recently Added and may repeat a Continue book.
        _ = coverPickCoordinator.coverVersion
        return Array(viewModel.books.sorted { $0.addedAt > $1.addedAt }.prefix(12))
    }

    private var providerSetupCard: some View {
        HStack(spacing: 12) {
            Text(ReadrDesign.aiGlyph)
                .font(.system(size: 17, design: .serif))
                .foregroundStyle(ReadrDesign.iris)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Connect an AI provider")
                    .readrSans(13, weight: .semibold)
                    .foregroundStyle(ReadrDesign.ink)
                Text("Ask your books questions with your own provider.")
                    .readrSans(11.5, relativeTo: .caption)
                    .foregroundStyle(ReadrDesign.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { isShowingSettings = true } label: {
                Text("Set Up")
                    .readrSans(12, weight: .semibold)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 13).padding(.vertical, 6)
                    .background(ReadrDesign.elevated, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(ReadrDesign.line))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(ReadrDesign.ink)
            .accessibilityIdentifier("readrConnectProviderButton")
        }
        .padding(16)
        .frame(maxWidth: 440)
        .background(ReadrDesign.paper, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(ReadrDesign.line))
    }
}

struct ReadrLibraryShelf<Content: View>: View {
    let title: String
    let count: Int
    let inset: CGFloat
    let identifier: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .readrSerif(17, weight: .semibold, relativeTo: .headline)
                    .foregroundStyle(ReadrDesign.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(count.formatted())
                    .readrSans(11, relativeTo: .caption)
                    .foregroundStyle(ReadrDesign.faint)
            }
            .padding(.horizontal, inset).padding(.top, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 24, content: content)
                    .padding(.horizontal, inset).padding(.vertical, 12)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}
