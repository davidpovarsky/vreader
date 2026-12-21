// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Purpose: Sheet that LibraryView presents when the user taps a
// non-`.local` row. Shows the lazy-download coordinator's live
// progress for the tapped book and surfaces the outcome (success →
// auto-dismiss; failure → retry). Feature #47 WI-6.
// Drawn as a row of Yuedu-reader cba03375's download manager
// (Modules/Features/Settings/DownloadManagementView.swift, activeDownloadsSection): the title
// and its progress label, the bar, then the size and small bordered buttons, in a form under
// an ✕. The app downloads one book from its backup, so the form holds that one row.
//
// @coordinates-with: LibraryView.swift, LazyDownloadCoordinator.swift,
//   LibraryBookItem.swift,
//   dev-docs/plans/20260503-feature-47-selective-picker-lazy-load.md

import SwiftUI

/// Modal sheet bound to one fingerprintKey's lazy-download progress.
/// Drives the UI from the `@Observable` `LazyDownloadCoordinator`'s
/// `progressByKey` + `outcomes` dictionaries. Auto-dismisses on
/// completion; offers "Retry" on failure (re-posts the same
/// `libraryRowTappedWhileNotLocal` notification so LibraryView's
/// existing observer kicks off the next attempt).
struct BookDownloadSheet: View {
    let book: LibraryBookItem
    /// Bound to LibraryView's @State sheet item — set to nil to dismiss.
    @Binding var presentedBook: LibraryBookItem?
    @Environment(\.lazyDownloadCoordinator) private var coordinator

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    row
                        .padding(.vertical, 4)
                } header: {
                    Text(sectionTitle).foregroundStyle(DSColor.textSecondary)
                }
                .listRowBackground(DSColor.surface)
            }
            .yueduSettingsSurface()
            .navigationTitle(homeText("Download"))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // Hides the sheet; the download goes on.
                    Button {
                        presentedBook = nil
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Hide")
                    .accessibilityIdentifier("bookDownloadHide")
                }
            }
        }
        .presentationDetents([.medium])
        .onChange(of: outcome) { _, newOutcome in
            // Auto-dismiss on success after a short delay so the user
            // sees the "Downloaded" state for a frame.
            if case .completed = newOutcome {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    presentedBook = nil
                    coordinator?.clearOutcome(for: book.fingerprintKey)
                }
            }
        }
    }

    private var sectionTitle: String {
        switch outcome {
        case .completed: String(localized: "Downloaded")
        case .failed: String(localized: "Download failed")
        case .none: String(localized: "Downloading…")
        }
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(book.title)
                        .font(DSFont.body)
                        .foregroundStyle(DSColor.textPrimary)
                    if let author = book.author {
                        Text(author)
                            .font(DSFont.caption)
                            .foregroundStyle(DSColor.textSecondary)
                    }
                }
                Spacer()
                Text(progressLabel)
                    .font(DSFont.caption.monospacedDigit())
                    .foregroundStyle(DSColor.textSecondary)
            }
            progressBar
            HStack {
                Text(sizeLabel)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .lineLimit(3)
                Spacer()
                if case .failed = outcome {
                    Button {
                        NotificationCenter.default.post(
                            name: .libraryRowTappedWhileNotLocal,
                            object: nil,
                            userInfo: [
                                "fingerprintKey": book.fingerprintKey,
                                "fileState": book.fileState.rawValue
                            ]
                        )
                    } label: {
                        Label("Retry", systemImage: "arrow.clockwise.circle")
                    }
                    .font(DSFont.caption.weight(.medium))
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .accessibilityIdentifier("bookDownloadRetry")
                    Button(role: .cancel) {
                        coordinator?.clearOutcome(for: book.fingerprintKey)
                        presentedBook = nil
                    } label: {
                        Label("Cancel", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(DSColor.textSecondary)
                    .accessibilityIdentifier("bookDownloadCancel")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bookDownloadRow")
    }

    @ViewBuilder
    private var progressBar: some View {
        switch outcome {
        case .completed:
            ProgressView(value: 1).tint(DSColor.accent)
        case .failed:
            ProgressView(value: fraction ?? 0).tint(DSColor.textSecondary)
        case .none:
            if let fraction {
                ProgressView(value: fraction).tint(DSColor.accent)
            } else {
                ProgressView().frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - Coordinator state derivations

    private var currentProgress: LazyDownloadProgress? {
        coordinator?.progressByKey[book.fingerprintKey]
    }

    private var outcome: LazyDownloadOutcome? {
        coordinator?.outcomes[book.fingerprintKey]
    }

    private var fraction: Double? {
        guard let progress = currentProgress, let total = progress.totalBytes, total > 0 else { return nil }
        return min(1, Double(progress.bytesWritten) / Double(total))
    }

    private var progressLabel: String {
        if case .completed = outcome { return 1.0.formatted(.percent) }
        return fraction?.formatted(.percent.precision(.fractionLength(0))) ?? ""
    }

    /// What has come and what will, or why it stopped.
    private var sizeLabel: String {
        if case .failed(_, let reason) = outcome { return reason }
        guard let progress = currentProgress else { return "" }
        if let total = progress.totalBytes, total > 0 {
            return "\(formatBytes(progress.bytesWritten)) / \(formatBytes(total))"
        }
        return formatBytes(progress.bytesWritten)
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
