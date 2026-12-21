// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Bookshelf/
// RemoteLibraryBookDetailView.swift, which upstream shows for a public library's book. The host's
// catalog has no description; the place, year and subjects it does have are the information.

import SwiftUI

struct HebrewBooksBookDetailView: View {
    let book: HebrewBooksCatalogBook

    @StateObject private var actions = CatalogActionModel()
    @Environment(\.bookImporter) private var bookImporter
    @Environment(\.persistenceActor) private var persistenceActor

    private var isInLibrary: Bool { actions.savedItemIDs.contains(book.stableCoverKey) }

    var body: some View {
        BookDetailScaffold(title: book.title, compactAction: readAction) {
            BookDetailHero(
                cover: HebrewBooksGeneratedCover(book: book, cornerRadius: DSRadius.md),
                title: book.title, author: book.author ?? "", meta: book.metadataLine ?? "",
                primary: readAction, secondary: libraryAction,
                source: BookDetailHeroSource(name: "HebrewBooks", facts: ["PDF"])
            )
        } content: {
            VStack(spacing: DSSpacing.xl) {
                BookDetailActionStatus(actions: actions)
                BookDetailInfoSection(items: infoItems)
            }
        } actions: {
            if let page = URL(string: "https://hebrewbooks.org/\(book.id)") {
                ShareLink(item: page)
            }
        }
        .onDisappear { actions.cancelForDisappearance() }
        .catalogReader(actions)
    }

    private var readAction: BookDetailAction {
        BookDetailAction(title: sourcesText("Start reading"), systemImage: "book", isBusy: actions.action == .read,
                         isEnabled: actions.action == nil, identifier: "hebrewBooksRead", action: { begin(.read) })
    }

    private var libraryAction: BookDetailAction {
        BookDetailAction(title: isInLibrary ? sourcesText("In the library") : sourcesText("Add to library"),
                         systemImage: isInLibrary ? "checkmark" : "plus", isBusy: actions.action == .addToLibrary,
                         isEnabled: actions.action == nil && !isInLibrary, identifier: "hebrewBooksSave",
                         action: { begin(.addToLibrary) })
    }

    private var infoItems: [BookDetailInfoItem] {
        var items = [BookDetailInfoItem(id: "catalog", label: sourcesText("Source"), value: "HebrewBooks"),
                     BookDetailInfoItem(id: "format", label: String(localized: "Format"), value: "PDF")]
        if let place = book.printingPlace {
            items.append(BookDetailInfoItem(id: "place", label: sourcesText("Printed in"), value: place))
        }
        if let year = book.printingYear {
            items.append(BookDetailInfoItem(id: "year", label: sourcesText("Year"), value: year))
        }
        if !book.topics.isEmpty {
            items.append(BookDetailInfoItem(id: "topics", label: sourcesText("Subjects"), value: book.topics))
        }
        return items
    }

    private func begin(_ action: CatalogActionModel.Action) {
        actions.begin(action, book: book, importer: bookImporter, persistence: persistenceActor)
    }
}
