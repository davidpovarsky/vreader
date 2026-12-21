import SwiftUI

/// The sources as Yuedu's own tiles, on the Sources tab.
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
