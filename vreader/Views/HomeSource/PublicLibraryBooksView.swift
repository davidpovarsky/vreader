// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375, Modules/Features/Explore/PublicLibrary/
// PublicLibraryBooksView.swift (PublicLibraryCover, PublicLibraryBookCard,
// PublicLibraryBooksGrid). The cover is the caller's. Left out: the covers' frames, kept
// upstream for a card carousel it no longer shows.

import SwiftUI

/// A store book's artwork: 2:3, nearly square corners and the store's soft shadow.
struct PublicLibraryCover<Artwork: View>: View {
    @ViewBuilder let artwork: () -> Artwork

    var body: some View {
        Color.clear
            .aspectRatio(DSLayout.discoverCoverAspectRatio, contentMode: .fit)
            .overlay { artwork() }
            .clipShape(RoundedRectangle(cornerRadius: DSRadius.searchListCover))
            .shadow(color: Color.black.opacity(0.3), radius: 18, y: 10)
            .accessibilityHidden(true)
    }
}

/// The cover, two lines of title, one of author, and a quiet line where the store has its price.
struct PublicLibraryBookCard<Artwork: View>: View {
    let title: String
    let author: String?
    let detail: String
    var isBusy = false
    @ViewBuilder let artwork: () -> Artwork

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            PublicLibraryCover(artwork: artwork)
                .overlay {
                    if isBusy {
                        ProgressView()
                            .controlSize(.large)
                            .padding(DSSpacing.md)
                            .background(.regularMaterial, in: Circle())
                    }
                }
                .padding(.bottom, DSSpacing.sm)
            Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                .lineLimit(2, reservesSpace: true)
            Text(author ?? "").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                .lineLimit(1, reservesSpace: true)
            Text(detail)
                .font(DSFont.caption.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                .lineLimit(1)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue([author, detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

/// As many covers to a row as fit, one at accessibility text sizes.
struct PublicLibraryBooksGrid<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .body) private var minimumWidth = SourcesLayout.minimumGridCoverWidth

    private var columns: [GridItem] {
        textSize.isAccessibilitySize ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: minimumWidth), spacing: DSSpacing.lg, alignment: .top)]
    }

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: DSSpacing.xl) {
            content()
        }
        .padding(.horizontal, SourcesLayout.publicLibraryMargin)
        .padding(.vertical, DSSpacing.lg)
    }
}
