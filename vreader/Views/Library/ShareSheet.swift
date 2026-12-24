// Purpose: Share sheet wrapper for sharing book files via UIActivityViewController.
// Presented from the library context menu "Share" action.
//
// Key decisions:
// - Uses UIViewControllerRepresentable to wrap UIActivityViewController.
// - Shares the actual file under the book's title: in the library it is named by its fingerprint,
//   and that is the name the recipient got.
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
        [namedFile(for: book)]
    }

    /// The book's file under its title, kept in a folder of its own so that two books of one title stay apart.
    /// The library's file itself when it cannot be copied; an online book's file only names the book.
    nonisolated static func namedFile(for book: LibraryBookItem) -> URL {
        let original = book.resolvedFileURL
        let files = FileManager.default
        guard OnlineBookIdentity(fileURL: original) == nil, files.fileExists(atPath: original.path) else { return original }
        let folder = files.temporaryDirectory.appendingPathComponent("vreader-share", isDirectory: true)
            .appendingPathComponent(original.deletingPathExtension().lastPathComponent, isDirectory: true)
        let named = folder.appendingPathComponent(fileName(title: book.title, pathExtension: original.pathExtension))
        // The fingerprint in the folder's name stands for the content, so a copy made before is still right.
        if files.fileExists(atPath: named.path) { return named }
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try files.copyItem(at: original, to: named)
            return named
        } catch {
            return original
        }
    }

    /// A title as a file name. File names are limited to 255 bytes, not characters.
    nonisolated static func fileName(title: String, pathExtension: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters)
        // A Hebrew abbreviation keeps its mark: gershayim is allowed where the plain quote is not.
        var name = title.replacingOccurrences(of: #"(?<=\p{Hebrew})"(?=\p{Hebrew})"#, with: "\u{05F4}", options: .regularExpression)
            .components(separatedBy: unsafe).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        let ending = "." + pathExtension
        if !pathExtension.isEmpty, name.lowercased().hasSuffix(ending.lowercased()) { name.removeLast(ending.count) }
        while name.utf8.count > 200 { name.removeLast() }
        if name.isEmpty { name = "Book" }
        return pathExtension.isEmpty ? name : name + ending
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
