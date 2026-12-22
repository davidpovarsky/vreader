// Purpose: Share sheet wrapper for sharing book files via UIActivityViewController.
// Presented from the library context menu "Share" action.
//
// Key decisions:
// - Uses UIViewControllerRepresentable to wrap UIActivityViewController.
// - Shares the book's sandbox file URL so recipients get the actual file.
// - Static `activityItems(for:)` method exposed for testability.
// - An online book's file only names the book: its downloaded chapters are shared as one text
//   instead, and with none downloaded the sheet says so. Upstream has no export of an online book.
//
// @coordinates-with: LibraryView.swift, LibraryBookItem.swift

import SwiftUI

/// Share sheet for sharing a book file.
struct ShareSheet: View {
    let book: LibraryBookItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if OnlineBookIdentity(fileURL: book.resolvedFileURL) != nil {
            OnlineBookShareView(book: book)
        } else {
            ShareActivityView(activityItems: Self.activityItems(for: book))
                .ignoresSafeArea()
        }
    }

    /// Returns the activity items for sharing. Exposed as a static method for testability.
    nonisolated static func activityItems(for book: LibraryBookItem) -> [Any] {
        [book.resolvedFileURL]
    }
}

/// An online book's downloaded chapters, as one text file.
private struct OnlineBookShareView: View {
    let book: LibraryBookItem

    @Environment(\.dismiss) private var dismiss
    @State private var file: URL?
    @State private var isPreparing = true
    @State private var failure: String?

    var body: some View {
        Group {
            if let file {
                ShareActivityView(activityItems: [file]).ignoresSafeArea()
            } else if isPreparing {
                ProgressView()
            } else {
                NavigationStack {
                    ContentUnavailableView {
                        Label(sourcesText("No chapters downloaded"), systemImage: "icloud.and.arrow.down")
                    } description: {
                        Text(failure ?? sourcesText(
                            "This book is read from its site. Chapters you read are kept on this device, and those can be shared as text."))
                    }
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                    }
                }
            }
        }
        .task {
            do {
                file = try await OnlineBookText.exportFile(fileURL: book.resolvedFileURL, title: book.title)
            } catch {
                failure = error.localizedDescription
            }
            isPreparing = false
        }
    }
}

/// UIViewControllerRepresentable wrapper for UIActivityViewController.
struct ShareActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(
            activityItems: activityItems,
            applicationActivities: nil
        )
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
