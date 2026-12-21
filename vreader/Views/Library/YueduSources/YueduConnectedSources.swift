import SwiftUI

// VReader host adapter. Original Yuedu card/section/grid implementations draw
// the view; no recreated card body and no independent library storage.
struct YueduConnectedSources: View {
    let entries: [UnifiedSourceEntry]
    let onOpen: (UnifiedSourceRoute) -> Void
    let onManage: () -> Void

    var body: some View {
        LibrarySection(String(localized: "Sources", table: "YueduSources"), accessory: {
            Menu {
                LibraryLayoutMenuItems()
                Divider()
                Button(String(localized: "Manage Catalogs", table: "YueduSources"), systemImage: "slider.horizontal.3", action: onManage)
            } label: {
                LibrarySectionAccessoryLabel()
            }
            .accessibilityLabel(String(localized: "Source layout and settings", table: "YueduSources"))
        }) { layout in
            ConnectedSourceTiles(entries: entries, layout: layout, onOpen: onOpen)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("yueduConnectedSources")
    }
}

struct ConnectedSourceTiles: View {
    let entries: [UnifiedSourceEntry]
    let layout: ExploreEntryLabel.Layout
    let onOpen: (UnifiedSourceRoute) -> Void

    var body: some View {
        ForEach(entries) { entry in
            Button {
                onOpen(entry.route)
            } label: {
                ExploreEntryLabel(title: entry.title, artwork: .symbol(entry.symbol),
                                  layout: layout, subtitle: entry.subtitle,
                                  corner: entry.count.map { .count($0) })
            }
            .buttonStyle(ExploreTileButtonStyle())
            .accessibilityIdentifier("yueduSource_" + entry.id)
            .accessibilityLabel(entry.title)
            .accessibilityValue(entry.count.map { String($0) } ?? "")
        }
    }
}
