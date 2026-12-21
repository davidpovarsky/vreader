// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader, cba03375ad378a69479ab37d89fd5f88970a0bcc:
// Modules/Features/Bookshelf/BookshelfGridSelection.swift and ShelfPagerRowSwipeArbiter.swift.
import SwiftUI
import UIKit

// MARK: - Grid selection style

/// How a shelf-grid cover shows where it stands while Select is on, after Apple Books'
/// library in edit mode: a cover left out of the selection dims under an empty ring; a
/// selected one stays at full strength, lifts, and carries a check.
enum BookshelfGridSelectionStyle {
    /// Where a selected cover grows from: two thirds of the way down, so most of the
    /// growth goes up into the gap above the cover and only a little toward its title.
    static let liftAnchor = UnitPoint(x: 0.5, y: 2.0 / 3.0)

    /// How much a selected cover grows. The growth is held in points instead of as a ratio,
    /// so two selected neighbours still keep a gap.
    static func liftScale(coverSize: CGSize, columnSpacing: CGFloat) -> CGFloat {
        guard coverSize.width > 0, coverSize.height > 0 else { return 1 }
        let widthGrowth = max(columnSpacing - DSSpacing.xs, 0)
        let growth = min(
            widthGrowth / coverSize.width,
            ShelfLayout.selectedCoverHeightGrowth / coverSize.height
        )
        return min(1 + growth, ShelfLayout.selectedCoverMaximumScale)
    }
}

// MARK: - Selection mark

/// The circle in a grid cover's corner while Select is on: an empty white ring, or a black
/// disc with a white ring and check once selected. Decorative: the cell tells VoiceOver the
/// same thing through its `.isSelected` trait.
struct BookshelfSelectionMark: View {
    let isSelected: Bool

    var body: some View {
        ZStack {
            if isSelected {
                Circle()
                    .fill(ShelfColor.selectionMarkFill)
                Image(systemName: "checkmark")
                    .font(DSFont.fixed(size: ShelfLayout.selectionCheckmarkSize, weight: .bold))
                    .foregroundStyle(ShelfColor.selectionMarkForeground)
            }
            Circle()
                .strokeBorder(ShelfColor.selectionMarkForeground, lineWidth: ShelfLayout.selectionMarkLineWidth)
        }
        .frame(width: ShelfLayout.selectionMarkSize, height: ShelfLayout.selectionMarkSize)
        // One halo around the whole mark, not one per layer inside it.
        .compositingGroup()
        .shadow(color: ShelfColor.selectionMarkShadow, radius: ShelfLayout.selectionMarkShadowRadius)
        .accessibilityHidden(true)
    }
}

// MARK: - Swipes

/// Whether a shelf list row gets its trailing swipe. Not under VoiceOver or Switch Control:
/// neither can make the gesture, and the system would offer the swipe's button beside the
/// row's own action, so there the row's action stands alone.
enum BookshelfRowSwipe {
    static func isOffered(voiceOverEnabled: Bool, switchControlEnabled: Bool) -> Bool {
        !voiceOverEnabled && !switchControlEnabled
    }
}

/// Lets a shelf row's swipe actions win over the group pager's paging pan.
///
/// Every list page sits in the shelf's pager, a horizontal paging `ScrollView`. Its pan and
/// the list's swipe-action pan both want a horizontal drag, and the pager took it. Attached
/// to a book row, this makes the pager's pan wait for the failure of the pans its list adds
/// beside its own scroll pan. A drag that opens the row's actions keeps them; one they do
/// not answer fails them at once and pages as before.
struct ShelfPagerRowSwipeArbiter: UIViewRepresentable {
    func makeUIView(context: Context) -> ProbeView { ProbeView() }
    func updateUIView(_ view: ProbeView, context: Context) {}

    final class ProbeView: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil,
                  let list = ancestor(of: self, ofType: UICollectionView.self),
                  let pager = ancestor(of: list, ofType: UIScrollView.self)
            else { return }
            for recognizer in list.gestureRecognizers ?? []
            where recognizer is UIPanGestureRecognizer && recognizer !== list.panGestureRecognizer {
                pager.panGestureRecognizer.require(toFail: recognizer)
            }
        }

        private func ancestor<T: UIView>(of view: UIView, ofType type: T.Type) -> T? {
            var candidate = view.superview
            while let current = candidate {
                if let match = current as? T { return match }
                candidate = current.superview
            }
            return nil
        }
    }
}
