// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Presentation adapted from CHANG-JUI-LIN/Yuedu-reader cba03375: BookDetailComponents.swift
// (BookDetailHero's cover, title and primary action). Downloading is the host's.
//
// Purpose: Detail view for a single OPDS entry (book).
// Shows cover, metadata, and download buttons for each available format.
//
// Key decisions:
// - Download buttons for each acquisition link.
// - Shows format label (EPUB, PDF) on each button.
// - Downloads via OPDSClient, imports via BookImporter notification.
// - Progress indicator during download.
//
// @coordinates-with: OPDSModels.swift, OPDSClient.swift, BookImporter.swift

import SwiftUI

/// Detail view for a single OPDS catalog entry.
struct OPDSEntryView: View {
    let entry: OPDSEntry
    let baseURL: URL?
    let credentials: OPDSCredentials?

    @State private var isDownloading = false
    @State private var downloadError: String?
    @State private var downloadSuccess = false

    private let client = OPDSClient()

    var body: some View {
        ScrollView {
            VStack(spacing: DSSpacing.xl) {
                // Cover image
                if let coverURL = entry.coverURL(against: baseURL) {
                    AsyncImage(url: coverURL) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } placeholder: {
                        Rectangle()
                            .fill(DSColor.neutralControlFill)
                            .aspectRatio(DSLayout.discoverCoverAspectRatio, contentMode: .fit)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
                    .frame(maxWidth: SourcesLayout.detailCoverWidth, maxHeight: SourcesLayout.detailCoverHeight)
                    .shadow(color: SourcesLayout.detailCoverShadow, radius: 18, y: 10)
                    .accessibilityHidden(true)
                }

                // Title and author
                VStack(spacing: DSSpacing.xs) {
                    Text(entry.title)
                        .font(DSFont.title2.weight(.bold))
                        .foregroundStyle(DSColor.textPrimary)

                    if let author = entry.author {
                        Text(author)
                            .font(DSFont.subheadline)
                            .foregroundStyle(DSColor.textSecondary)
                    }
                }
                .multilineTextAlignment(.center)

                // Download buttons
                VStack(spacing: DSSpacing.md) {
                    ForEach(
                        Array(entry.acquisitionLinks.enumerated()),
                        id: \.offset
                    ) { _, link in
                        downloadButton(for: link)
                    }
                }

                if let error = downloadError {
                    Text(error)
                        .font(DSFont.subheadline)
                        .foregroundStyle(DSColor.destructive)
                        .multilineTextAlignment(.center)
                }

                if downloadSuccess {
                    Label("Downloaded! Book added to library.", systemImage: "checkmark.circle.fill")
                        .font(DSFont.subheadline)
                        .foregroundStyle(DSColor.textSecondary)
                        .accessibilityIdentifier("opdsDownloadSuccess")
                }

                // Summary
                if let summary = entry.summary {
                    Text(summary)
                        .font(DSFont.body)
                        .foregroundStyle(DSColor.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(DSSpacing.lg)
                        .interfaceCardSurface(in: RoundedRectangle(cornerRadius: DSRadius.lg, style: .continuous))
                }
            }
            .padding(DSSpacing.lg)
            .frame(maxWidth: SourcesLayout.readableCompactWidth)
            .frame(maxWidth: .infinity)
        }
        .sourcesPageSurface()
        .navigationTitle(entry.title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("opdsEntryDetail")
    }

    // MARK: - Download

    private func downloadButton(for link: OPDSLink) -> some View {
        Button {
            Task { await download(link: link) }
        } label: {
            HStack {
                if isDownloading {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "arrow.down.circle.fill")
                }
                Text("Download \(link.formatLabel ?? String(localized: "Book"))")
            }
            .font(DSFont.headline)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(isDownloading)
        .accessibilityIdentifier("opdsDownload_\(link.formatLabel ?? "unknown")")
    }

    private func download(link: OPDSLink) async {
        guard let downloadURL = link.resolvedHref(against: baseURL) else {
            downloadError = String(localized: "Invalid download URL.")
            return
        }

        isDownloading = true
        downloadError = nil
        downloadSuccess = false

        do {
            let tempURL = try await client.downloadBook(
                url: downloadURL,
                credentials: credentials
            )

            // Determine file extension from MIME type or URL
            let ext = fileExtension(for: link)
            let namedURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(entry.title).\(ext)")

            // Move to named temp file for BookImporter
            try? FileManager.default.removeItem(at: namedURL)
            try FileManager.default.moveItem(at: tempURL, to: namedURL)

            // Notify for import (the library view handles the actual import)
            NotificationCenter.default.post(
                name: .opdsBookDownloaded,
                object: nil,
                userInfo: ["url": namedURL, "title": entry.title]
            )

            downloadSuccess = true
        } catch {
            downloadError = error.localizedDescription
        }

        isDownloading = false
    }

    private func fileExtension(for link: OPDSLink) -> String {
        if let type = link.type {
            if type.contains("epub") { return "epub" }
            if type.contains("pdf") { return "pdf" }
        }
        // Fall back to URL extension
        let pathExt = URL(string: link.href)?.pathExtension
        return pathExt?.isEmpty == false ? pathExt! : "epub"
    }
}

// MARK: - Notification

extension Notification.Name {
    /// Posted when a book is downloaded from an OPDS catalog.
    /// userInfo: ["url": URL, "title": String]
    static let opdsBookDownloaded = Notification.Name("opdsBookDownloaded")
}
