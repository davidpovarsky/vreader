// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from Yuedu cba03375, RootTabCustomization.swift and ContentView.swift.
// See docs/third-party/Yuedu-root-tabs.md for source and changes.
import SwiftUI

extension LibraryView {
    func openConnectedSource(_ route: UnifiedSourceRoute) {
        switch route {
        case .allBooks: sidebarSelection = .allBooks
        case .pdfs: sidebarSelection = .pdfs
        case .hebrewBooks: sidebarSelection = .hebrewBooks
        case .catalog(let id): sidebarSelection = .catalog(id)
        }
    }
}
