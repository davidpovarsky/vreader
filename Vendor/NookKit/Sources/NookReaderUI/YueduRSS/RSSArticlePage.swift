// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// The host's way to one article of the shared store, for the home's article cards. The page is
// Yuedu's own (RSSArticleReaderView), read as its feed pages open it.
import NookKit
import SwiftUI

public struct RSSArticlePage: View {
    private let articleID: String

    public init(articleID: String) { self.articleID = articleID }

    public var body: some View {
        RSSArticleReaderView(articleID: articleID)
            .onAppear { ReaderStore.shared.setRead(articleID: articleID, isRead: true) }
    }
}
