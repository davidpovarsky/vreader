// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu cba03375, RootTabCustomization.swift and ContentView.swift.
// See docs/third-party/Yuedu-root-tabs.md for source and changes.
import SwiftUI

enum RootTabItem: String, CaseIterable, Codable, Hashable, Identifiable {
    case bookshelf
    case explore
    /// 資源庫 (Phase 5 plan, decisions 30 and 31): every library and source, RSS's feeds too.
    case library
    case search
    case settings
    /// No longer a tab (decision 30): its feeds are in 資源庫. Kept so a reader's custom RSS
    /// tab icon and the lists and theme packs naming it still decode; never drawn.
    case rss

    var id: String { rawValue }

    /// The tabs drawn, in their default order: 探索・書架・資源庫・設定・搜尋 (decision 30; 搜尋
    /// moved to the far right, 2026-10-16; 探索 first, and the app opens on it, 2026-10-25). The
    /// reader can rearrange them (#92, `GlobalSettings.rootTabOrderIDs`); with no saved order
    /// this is the order drawn. The saved visible list keeps this order regardless.
    static let tabs: [RootTabItem] = [.explore, .bookshelf, .library, .settings, .search]

    var defaultSystemImage: String {
        switch self {
        case .bookshelf: return "books.vertical.fill"
        case .explore: return "safari.fill"
        case .library: return "building.columns.fill"
        case .rss: return "newspaper.fill"
        case .settings: return "gearshape.fill"
        // No filled variant exists for the glass; this is the intended icon.
        case .search: return "magnifyingglass"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .explore: "Explore"
        case .bookshelf: "Library"
        case .library: "Sources"
        case .settings: "Settings"
        case .search: "Search"
        case .rss: "RSS"
        }
    }
}
