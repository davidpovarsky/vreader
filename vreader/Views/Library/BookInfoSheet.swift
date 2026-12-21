// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/HomeView.swift (EditBookSheet).
// Host changes: a book can be in several collections, so the group's chips switch each one on
// or off and the field names a new one. The host stores no description, no cover address and
// no online cover search, so those sections are left out. Its file facts and reading activity
// follow upstream's progress section.
import SwiftUI

// MARK: - ViewModel

/// The formatted facts of a book, testable without rendering.
struct BookInfoViewModel {
    let title: String
    let author: String
    let formatDisplay: String
    let fileSize: String
    let dateAdded: String
    let lastRead: String?
    let readingTime: String?
    let formatIcon: String

    init(book: LibraryBookItem) {
        self.title = book.title
        self.author = book.author ?? String(localized: "Unknown Author")
        self.formatDisplay = Self.displayFormat(book.format)
        self.fileSize = book.fileByteCount > 0
            ? FileSizeFormatter.format(byteCount: book.fileByteCount)
            : String(localized: "Unknown")
        self.dateAdded = Self.formatDate(book.addedAt)
        self.lastRead = book.lastReadAt.map { Self.formatDate($0) }
        self.readingTime = book.formattedReadingTime
        self.formatIcon = book.formatIcon
    }

    private static func displayFormat(_ format: String) -> String {
        switch format.lowercased() {
        case "md": return "Markdown"
        default: return format.uppercased(with: Locale(identifier: "en_US_POSIX"))
        }
    }

    private static func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

/// What the page saves: the title and author as typed, and every collection the book is in.
struct BookInfoEdit: Equatable, Sendable {
    var title: String
    var author: String
    var collections: Set<String>

    init(title: String, author: String, collections: Set<String>) {
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.author = author.trimmingCharacters(in: .whitespacesAndNewlines)
        self.collections = collections
    }
}

// MARK: - View

struct BookInfoSheet: View {
    let book: LibraryBookItem
    let allCollections: [String]
    /// Tells the library that the book's cover changed.
    let onCoverChange: () -> Void
    let onSave: (BookInfoEdit) async throws -> Void

    @State private var titleInput: String
    @State private var authorInput: String
    @State private var collectionInput = ""
    @State private var chosenCollections: Set<String>
    @State private var coverPicker = CoverPickCoordinator()
    @State private var isSaving = false
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.horizontalSizeClass) private var sizeClass

    init(
        book: LibraryBookItem, allCollections: [String],
        onCoverChange: @escaping () -> Void, onSave: @escaping (BookInfoEdit) async throws -> Void
    ) {
        self.book = book
        self.allCollections = allCollections
        self.onCoverChange = onCoverChange
        self.onSave = onSave
        _titleInput = State(initialValue: book.title)
        _authorInput = State(initialValue: book.author ?? "")
        _chosenCollections = State(initialValue: Set(book.collectionNames))
    }

    var body: some View {
        NavigationStack {
            editorContent
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel(String(localized: "Close"))
                        .accessibilityIdentifier("bookInfo.close")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: save) {
                            Image(systemName: "checkmark")
                        }
                        .accessibilityLabel(String(localized: "Done"))
                        .accessibilityIdentifier("bookInfo.done")
                        .disabled(isSaving || titleInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
        }
        .coverPicker(coverPicker)
        .onChange(of: coverPicker.coverVersion) { onCoverChange() }
    }

    private var editorContent: some View {
        Form {
            coverSection
            basicSection
            progressSection
            fileSection
        }
        .frame(maxWidth: sizeClass == .regular ? ShelfLayout.readableCompactWidth : .infinity)
        .frame(maxWidth: .infinity)
        .scrollContentBackground(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .background(DSColor.groupedBackground.ignoresSafeArea())
        .navigationTitle("Book Info")
        .alert("Error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func save() {
        var collections = chosenCollections
        let typed = collectionInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typed.isEmpty { collections.insert(typed) }
        let edit = BookInfoEdit(title: titleInput, author: authorInput, collections: collections)
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await onSave(edit)
                dismiss()
            } catch {
                errorMessage = ErrorMessageAuditor.sanitize(error)
            }
        }
    }

    // MARK: - Sections

    private var basicSection: some View {
        Section {
            field(String(localized: "Title"), text: $titleInput, identifier: "bookInfo.title")
            field(String(localized: "Author"), text: $authorInput, identifier: "bookInfo.author")
            field(
                String(localized: "Collections"), prompt: String(localized: "New Collection"),
                text: $collectionInput, identifier: "bookInfo.collection")
            let names = allCollections + chosenCollections.subtracting(allCollections).sorted()
            if !names.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(names, id: \.self) { collectionChip($0) }
                    }
                }
            }
        } header: {
            header(shelfLocalized("Basic Information"))
        }
        .listRowBackground(DSColor.surface)
    }

    private func field(
        _ label: String, prompt: String? = nil, text: Binding<String>, identifier: String
    ) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(DSColor.textPrimary)
            Spacer()
            TextField(prompt ?? label, text: text)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(prompt ?? label)
                .accessibilityIdentifier(identifier)
        }
    }

    private func collectionChip(_ name: String) -> some View {
        let isChosen = chosenCollections.contains(name)
        return Button(name) {
            if isChosen { chosenCollections.remove(name) } else { chosenCollections.insert(name) }
        }
        .buttonStyle(.plain)
        .font(DSFont.caption)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(isChosen ? DSColor.accent.opacity(0.2) : Color.secondary.opacity(0.1))
        .foregroundStyle(isChosen ? DSColor.accent : DSColor.textSecondary)
        .clipShape(Capsule())
        .frame(minHeight: DSLayout.minimumTapTarget)
        .contentShape(Rectangle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("bookInfo.collection." + name)
    }

    private var progressSection: some View {
        let facts = BookInfoViewModel(book: book)
        return Section {
            fact(shelfLocalized("Reading Progress"), progressText)
            fact(String(localized: "Date Added"), facts.dateAdded)
            if let lastRead = facts.lastRead { fact(String(localized: "Last Read"), lastRead) }
            if let readingTime = facts.readingTime { fact(String(localized: "Reading Time"), readingTime) }
        } header: {
            header(String(localized: "Activity"))
        }
        .listRowBackground(DSColor.surface)
    }

    private var fileSection: some View {
        let facts = BookInfoViewModel(book: book)
        return Section {
            fact(String(localized: "Format"), facts.formatDisplay)
            fact(String(localized: "File Size"), facts.fileSize)
        } header: {
            header(shelfLocalized("File"))
        }
        .listRowBackground(DSColor.surface)
    }

    private var progressText: String {
        switch book.readingProgressState {
        case .notStarted: "0%"
        case .finished: "100%"
        case .inProgress(let fraction): "\(Int(fraction * 100))%"
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(DSColor.textPrimary)
            Spacer()
            Text(value)
                .foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func header(_ title: String) -> some View {
        Text(title).foregroundStyle(DSColor.textSecondary)
    }

    // MARK: - Cover

    /// The cover as the page's hero, a pick from Photos and a reset.
    @ViewBuilder
    private var coverSection: some View {
        // Full-bleed and card-less: the hero paints its own backdrop, so it takes
        // the row edge to edge and hands back a clear row instead of a surface.
        Section {
            coverHero
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }

        Section {
            Button {
                coverPicker.present(for: book)
            } label: {
                Label(shelfLocalized("Choose Image"), systemImage: "photo")
            }
            .accessibilityIdentifier("bookInfo.chooseCover")

            if hasCustomCover {
                Button(role: .destructive) {
                    do {
                        try CustomCoverStore.removeCover(for: book.fingerprintKey)
                        coverPicker.bumpCoverVersion()
                    } catch {
                        errorMessage = ErrorMessageAuditor.sanitize(error)
                    }
                } label: {
                    Label("Remove Cover", systemImage: "arrow.uturn.backward")
                }
                .accessibilityIdentifier("bookInfo.removeCover")
            }
        } header: {
            header(shelfLocalized("Cover"))
        }
        .listRowBackground(DSColor.surface)
    }

    private var hasCustomCover: Bool {
        _ = coverPicker.coverVersion
        return CustomCoverStore.hasCover(for: book.fingerprintKey)
    }

    private var coverArtwork: some View {
        BookshelfCoverArtwork(book: book, coverVersion: coverPicker.coverVersion)
    }

    /// The page opens on the cover: the artwork at a size worth looking at, lifted off a
    /// blurred wash of itself that melts into the page background.
    private var coverHero: some View {
        let shape = RoundedRectangle(cornerRadius: DSRadius.xl, style: .continuous)
        return coverArtwork
            .frame(width: ShelfLayout.heroWidth, height: ShelfLayout.heroHeight)
            .clipShape(shape)
            .overlay(shape.stroke(DSColor.textSecondary.opacity(0.2), lineWidth: 0.5))
            .shadow(
                color: ShelfColor.heroShadow,
                radius: ShelfLayout.heroShadowRadius,
                y: ShelfLayout.heroShadowOffsetY
            )
            .padding(.vertical, DSSpacing.xl)
            .frame(maxWidth: .infinity)
            .background { coverHeroBackdrop }
            // One image, not an interactive element; the buttons below act on it.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(shelfLocalized("Current cover"))
            .accessibilityAddTraits(.isImage)
    }

    /// The same artwork blurred out into a colour wash behind the hero. Purely decorative, so
    /// Reduce Transparency drops it and the cover sits on the plain page background instead.
    @ViewBuilder
    private var coverHeroBackdrop: some View {
        if !reduceTransparency {
            GeometryReader { proxy in
                coverArtwork
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    // `opaque: true` samples the edge pixels instead of the transparency
                    // outside the frame, so the wash keeps its strength at the edges.
                    .blur(radius: ShelfLayout.heroBackdropBlur, opaque: true)
                    .clipped()
            }
            .saturation(ShelfLayout.heroBackdropSaturation)
            .opacity(ShelfLayout.heroBackdropOpacity)
            .mask { coverHeroBackdropFade }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Soft top and bottom edges so the wash reads as light coming off the cover, not a band
    /// pasted across the top of the form.
    private var coverHeroBackdropFade: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.16),
                .init(color: .black, location: 0.58),
                .init(color: .clear, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}
