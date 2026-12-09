import SwiftUI

extension LibraryView {
    var yueduConnectedSources: some View {
        YueduConnectedSources(
            entries: ConnectedSourcesProjection.entries(
                catalogs: savedOPDSCatalogs,
                bookCount: viewModel.books.count,
                pdfCount: viewModel.books.filter { $0.format.lowercased() == "pdf" }.count
            ),
            onOpen: { route in
                switch route {
                case .allBooks: sidebarSelection = .allBooks
                case .pdfs: sidebarSelection = .pdfs
                case .hebrewBooks: sidebarSelection = .hebrewBooks
                case .catalog(let id): sidebarSelection = .catalog(id)
                }
            },
            onManage: { isShowingOPDSCatalogs = true }
        )
        .padding(.horizontal, homeContentInset)
        .padding(.vertical, 12)
    }
}
