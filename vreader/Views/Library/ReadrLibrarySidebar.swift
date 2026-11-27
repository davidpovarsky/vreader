// Wide-window navigation in Readr's quiet paper sidebar language.
// Every destination delegates to the existing LibraryView state and actions.
import SwiftUI

struct ReadrLibrarySidebar: View {
    @Binding var source: HomeSourceSelection
    @Binding var filter: LibraryFilter
    let catalogs: [OPDSSavedCatalog]
    let collections: [CollectionRecord]
    let bookCount: Int
    let isAIAvailable: Bool
    let onSettings: () -> Void
    let onCollections: () -> Void
    let onCatalogs: () -> Void
    let onAI: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "book.closed")
                    .font(.system(size: 18, weight: .light))
                Text("VReader")
                    .font(ReadrDesign.serif(20, weight: .semibold, relativeTo: .title3))
            }
            .foregroundStyle(ReadrDesign.ink)
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
            .accessibilityAddTraits(.isHeader)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    section("Library")
                    row("All Books", icon: "books.vertical", count: bookCount,
                        selected: source == .library && filter == .allBooks,
                        id: "readrSidebarLibrary") {
                        source = .library
                        filter = .allBooks
                    }
                    row("HebrewBooks", icon: "book.closed", selected: source == .hebrewBooks,
                        id: "readrSidebarHebrewBooks") { source = .hebrewBooks }

                    if !catalogs.isEmpty {
                        section("Catalogs")
                        ForEach(catalogs) { catalog in
                            row(catalog.name, icon: "globe", selected: source == .catalog(catalog.id),
                                id: "readrSidebarCatalog_\(catalog.id)") {
                                source = .catalog(catalog.id)
                            }
                        }
                    }

                    section("Collections")
                    ForEach(collections, id: \.name) { collection in
                        row(collection.name, icon: "folder",
                            selected: source == .library && filter == .collection(collection.name),
                            id: "readrSidebarCollection_\(collection.name)") {
                            source = .library
                            filter = .collection(collection.name)
                        }
                    }
                    row("Manage Collections", icon: "folder.badge.gearshape",
                        id: "readrSidebarManageCollections", action: onCollections)
                    row("OPDS Catalogs", icon: "globe",
                        id: "readrSidebarCatalogs", action: onCatalogs)
                }
                .padding(.horizontal, 12)
            }

            VStack(spacing: 4) {
                ReadrDesign.line.frame(height: 0.5).padding(.bottom, 8)
                if isAIAvailable {
                    Button(action: onAI) {
                        HStack(spacing: 10) {
                            Text(ReadrDesign.aiGlyph).font(ReadrDesign.serif(19))
                            Text("AI Chat").font(ReadrDesign.sans(13, weight: .medium))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(ReadrDesign.iris)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("readrSidebarAI")
                }
                row("Settings", icon: "gearshape", id: "readrSidebarSettings", action: onSettings)
            }
            .padding(12)
        }
        .frame(width: 224)
        .frame(maxHeight: .infinity)
        .background(ReadrDesign.paper)
        .accessibilityIdentifier("readrLibrarySidebar")
    }

    private func section(_ title: String) -> some View {
        Text(title.uppercased())
            .font(ReadrDesign.sans(10, weight: .semibold, relativeTo: .caption2))
            .tracking(1.3)
            .foregroundStyle(ReadrDesign.muted)
            .padding(.horizontal, 12)
            .padding(.top, 18)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(
        _ title: String, icon: String, count: Int? = nil,
        selected: Bool = false, id: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 18)
                Text(title).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let count { Text(count.formatted()).monospacedDigit() }
            }
            .font(ReadrDesign.sans(13, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? ReadrDesign.ink : ReadrDesign.muted)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(selected ? ReadrDesign.ink.opacity(0.07) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}
