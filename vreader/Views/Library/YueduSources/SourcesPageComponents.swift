// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/SharedUI/Components/Components.swift (themedAppSurface),
// Modules/SharedUI/Adaptive/AdaptiveLayout.swift (AdaptiveSheetContainer),
// Modules/SharedUI/DesignSystem/InterfaceEffects.swift (interfaceSectionSurface),
// Modules/SharedUI/Components/SettingsRows.swift (SettingsRowLabel, role .action) and
// Modules/SharedUI/Components/BookCoverImage.swift (loading, skeleton and fallback).
// Classic appearance only: no themes, page pictures or frosted glass.

import SwiftUI
import UIKit

/// The words of the sources pages, in the catalog that belongs to them.
func sourcesText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "YueduSources")
}

/// Upstream DSLayout values the Sources pages need.
enum SourcesLayout {
    static let readableCompactWidth: CGFloat = 640
    static let readableExpandedWidth: CGFloat = 900
    static let readableWideWidth: CGFloat = 980
    /// `searchResultCoverWidth` and `searchResultCoverHeight`: a cover in a feed's list.
    static let listCoverWidth: CGFloat = 72
    static let listCoverHeight: CGFloat = 96
    /// `publicLibraryMinimumCoverWidth` and `publicLibraryMargin`.
    static let minimumGridCoverWidth: CGFloat = 148
    static let publicLibraryMargin: CGFloat = 32
    /// `searchListCoverWidth`, its height, its text spacing and `searchListHorizontalInset`.
    static let searchCoverWidth: CGFloat = 48
    static let searchCoverHeight: CGFloat = 72
    static let searchCoverTextSpacing: CGFloat = 14
    static let searchHorizontalInset: CGFloat = 29
}

extension View {
    /// `themedAppSurface` in the classic appearance: the grouped page behind a list, form or
    /// scroll view, up under the navigation bar.
    func sourcesPageSurface() -> some View {
        scrollContentBackground(.hidden)
            .background { DSColor.groupedBackground.ignoresSafeArea() }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .tint(DSColor.accent)
    }

    /// `interfaceSectionSurface`: the card a list section or row sits on.
    func sourcesSectionSurface() -> some View {
        listRowBackground(DSColor.surface)
    }

    /// `AdaptiveSheetContainer`: full width on a phone, a centred column on an iPad.
    func sourcesReadableWidth(_ maxWidth: CGFloat) -> some View {
        modifier(SourcesReadableWidth(maxWidth: maxWidth))
    }
}

private struct SourcesReadableWidth: ViewModifier {
    let maxWidth: CGFloat
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: horizontalSizeClass == .regular ? maxWidth : .infinity, alignment: .top)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// `SettingsRowLabel` with the role `.action`: a row that does something, in the tint.
struct SourcesActionLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .foregroundStyle(.tint)
    }
}

/// A book's cover from the network, as `BookCoverImage` draws one: a grey skeleton while it
/// loads, then the picture filling the frame its caller gives it, or the app's own jacket.
/// Addresses come from catalogs and book sites, so only http and https are asked, without the
/// source's cookies or credentials, and an oversized answer is dropped.
struct RemoteBookCover: View {
    let url: URL?
    let title: String
    let author: String?

    @State private var loaded: Loaded?
    @State private var failedURL: URL?

    private struct Loaded {
        let url: URL
        let image: UIImage
    }

    @MainActor private static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 200
        return cache
    }()
    private static let maximumBytes = 12 * 1024 * 1024
    private static let maximumSide: CGFloat = 900

    private var remoteURL: URL? {
        guard let url, let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host()?.isEmpty == false else { return nil }
        return url
    }

    private var image: UIImage? {
        guard let remoteURL else { return nil }
        if let loaded, loaded.url == remoteURL { return loaded.image }
        return Self.cache.object(forKey: remoteURL as NSURL)
    }

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let remoteURL, failedURL != remoteURL {
                    Rectangle().fill(DSColor.neutralControlFill)
                } else {
                    ReadrCoverPlaceholder(title: title, author: author)
                }
            }
            .clipped()
            .reportsCoverImage(image)
            .task(id: remoteURL) { await load() }
    }

    private func load() async {
        guard let remoteURL, image == nil else { return }
        do {
            let (data, response) = try await URLSession.shared.data(from: remoteURL)
            let isOK = (response as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? true
            guard isOK, data.count <= Self.maximumBytes, let picture = UIImage(data: data),
                  picture.size.width > 0, picture.size.height > 0 else {
                failedURL = remoteURL
                return
            }
            let scale = min(1, Self.maximumSide / max(picture.size.width, picture.size.height))
            let size = CGSize(width: max(1, picture.size.width * scale), height: max(1, picture.size.height * scale))
            guard let drawn = await picture.byPreparingThumbnail(ofSize: size) else {
                failedURL = remoteURL
                return
            }
            Self.cache.setObject(drawn, forKey: remoteURL as NSURL)
            loaded = Loaded(url: remoteURL, image: drawn)
        } catch {
            // A row scrolled away is not a cover that failed.
            if !Task.isCancelled { failedURL = remoteURL }
        }
    }
}
