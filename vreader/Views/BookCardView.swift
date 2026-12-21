// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/HomeView.swift (BookGridCell).
// Host changes: the book is the host's record; the translation badges are the host's, on the
// corners upstream leaves free; the menu's items come from the shelf; a long press opens the
// same menu, as the host's library always did.
import SwiftUI

struct BookCardView: View {
    let book: LibraryBookItem
    /// Bumped by parent when custom cover changes, to force reload.
    var coverVersion: Int = 0
    var translateProgress: BookTranslationProgress = .idle(total: 0)
    /// Select is on: a tap selects the book instead of opening it, and the cover shows
    /// whether it is in the selection. The shelf owns the selection; the cell reports taps.
    var isEditing: Bool = false
    var isSelected: Bool = false
    /// How much a selected cover lifts, from `BookshelfGridSelectionStyle.liftScale`.
    var selectedCoverScale: CGFloat = 1
    var onOpen: () -> Void = {}
    var onToggleSelection: () -> Void = {}
    var menu: () -> AnyView = { AnyView(EmptyView()) }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: DSLayout.bookshelfGridCoverTitleSpacing) {
            Button(action: activate) {
                ZStack(alignment: .topTrailing) {
                    coverView
                    progressBadge
                }
                // While Select is on, a cover out of the selection dims and one in it
                // lifts. The mark sits outside the dimming, so it stays white.
                .opacity(isEditing && !isSelected ? ShelfLayout.unselectedCoverOpacity : 1)
                .overlay(alignment: .bottomTrailing) {
                    if isEditing {
                        BookshelfSelectionMark(isSelected: isSelected)
                            .padding(DSSpacing.sm)
                            .transition(.opacity)
                    }
                }
                .scaleEffect(coverLiftScale, anchor: BookshelfGridSelectionStyle.liftAnchor)
                // However the selection changed: a tap, Select All, or clearing it.
                .animation(DSAnimation.standard, value: isSelected)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .font(DSFont.bookshelfGridTitle)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(DSColor.textPrimary)

                HStack(alignment: .center, spacing: 2) {
                    Text(book.author ?? "")
                        .font(DSFont.caption2)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    BookOverflowMenu(iconSize: 14, controlSize: 32, menu: menu)
                        // Select takes the per-book menu away, as it does in the list. It keeps
                        // its room, so the shelf does not reflow on the way in and out.
                        .opacity(isEditing ? 0 : 1)
                        .allowsHitTesting(!isEditing)
                }
            }
            // While selecting, the title and author select the book too.
            .contentShape(Rectangle())
            .gesture(TapGesture().onEnded(onToggleSelection), including: isEditing ? .all : .subviews)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .contextMenu { if !isEditing { menu() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityAddTraits(isEditing && isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { activate() }
        // The overflow menu is not its own element, so its items become the cell's rotor
        // actions instead, gone with the menu while selecting.
        .accessibilityActions { if !isEditing { menu() } }
        .accessibilityIdentifier("bookCard_\(book.fingerprintKey)")
    }

    /// Opens the book, or while selecting, puts it in or out of the selection.
    private func activate() {
        if isEditing {
            onToggleSelection()
        } else {
            onOpen()
        }
    }

    /// A selected cover lifts; with Reduce Motion it stays put and the dimming and the
    /// mark alone tell it apart.
    private var coverLiftScale: CGFloat {
        isEditing && isSelected && !reduceMotion ? selectedCoverScale : 1
    }

    private var coverView: some View {
        Color.clear
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay(BookshelfCoverArtwork(book: book, coverVersion: coverVersion))
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: ShelfLayout.coverCornerRadius))
            .shadow(color: .black.opacity(0.18), radius: 4, x: 0, y: 2)
            .overlay(alignment: .bottomTrailing) {
                // The selection mark takes this corner while selecting.
                if let symbol = ShelfMediaCoverBadge.symbol(for: book), !isEditing {
                    ShelfMediaCoverBadge(systemImage: symbol, glyphSize: 11)
                }
            }
            // Host only: the state of a whole-book translation.
            .overlay(alignment: .topLeading) {
                if translateProgress.phase == .completed {
                    LibraryCardTranslateBadge(progress: translateProgress).padding(6)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if translateProgress.phase == .running {
                    LibraryCardTranslateBadge(progress: translateProgress).padding(6)
                }
            }
    }

    /// The share read, on the cover's corner. A finished book carries none, as upstream.
    @ViewBuilder
    private var progressBadge: some View {
        if case .inProgress(let fraction) = book.readingProgressState, fraction > 0.01, fraction < 0.99 {
            Text("\(Int(fraction * 100))%")
                .font(DSFont.fixed(size: 10, weight: .semibold))
                .foregroundStyle(DSColor.textOnFixedFill)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(DSColor.accent.opacity(0.85))
                .clipShape(Capsule())
                .padding(6)
        }
    }

    // MARK: - Accessibility and its testing surface

    var accessibilityLabelForTesting: String { accessibilityLabel }
    var accessibilityHintForTesting: String { accessibilityHint }
    var progressStateForTesting: LibraryBookItem.ReadingProgressState { book.readingProgressState }

    private var accessibilityHint: String { String(localized: "Double tap to open") }

    private var accessibilityLabel: String {
        AccessibilityFormatters.accessibleBookDescription(
            title: book.title,
            author: book.author,
            format: book.format,
            readingTimeSeconds: book.totalReadingSeconds
        )
    }
}

// A cell takes its book plus closures, which cannot be compared: without this SwiftUI re-ran
// every visible cell on every change of the library. The closures only route actions back.
extension BookCardView: @MainActor Equatable {
    static func == (lhs: BookCardView, rhs: BookCardView) -> Bool {
        lhs.book == rhs.book
            && lhs.coverVersion == rhs.coverVersion
            && lhs.translateProgress == rhs.translateProgress
            && lhs.isEditing == rhs.isEditing
            && lhs.isSelected == rhs.isSelected
            && lhs.selectedCoverScale == rhs.selectedCoverScale
    }
}
