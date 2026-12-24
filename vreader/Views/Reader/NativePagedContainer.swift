#if canImport(UIKit)
import UIKit

/// Stable native page surfaces; layout and pagination share ReadrPageSpread.
@MainActor
final class NativePagedContainer: UIView, UIGestureRecognizerDelegate {
    static let textInset: CGFloat = 16
    let textView = NativePagedContainer.makeTextView(identifier: "nativeTextPagedColumn0")
    let secondTextView = NativePagedContainer.makeTextView(identifier: "nativeTextPagedColumn1")
    let spine = UIView()
    private let pageBody = UIView()
    var columns = 1
    var isRTL = false
    var pagedLayout: EPUBLayoutPreference?
    var readerToken: UUID?
    var highlightLookups: [[PersistedHighlightLookupEntry]] = [[], []]
    var onTemporaryHighlightCleared: (() -> Void)?
    private var fontSize: CGFloat = 18

    override init(frame: CGRect) {
        super.init(frame: frame)
        // SwiftUI puts the reader's own identifier on this view, so the pages carry theirs.
        pageBody.accessibilityIdentifier = "nativeTextPagedView"
        addSubview(pageBody)
        pageBody.addSubview(textView)
        pageBody.addSubview(secondTextView)
        pageBody.addSubview(spine)
        secondTextView.isHidden = true
        spine.isHidden = true
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleContentTap(_:)))
        tap.numberOfTapsRequired = 1
        tap.cancelsTouchesInView = false
        tap.delegate = self
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    private static func makeTextView(identifier: String) -> HighlightableTextView {
        let view = HighlightableTextView()
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.textContainer.lineFragmentPadding = 0
        view.textContainerInset = UIEdgeInsets(top: textInset, left: textInset,
                                              bottom: textInset, right: textInset)
        view.accessibilityIdentifier = identifier
        return view
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let count = columns == 2 ? 2 : 1
        let block = ReadrPageSpread.blockWidth(available: bounds.width, columns: count, fontSize: fontSize)
        pageBody.frame = CGRect(x: (bounds.width - block) / 2, y: 0, width: block, height: bounds.height)
        let spineWidth = count == 2 ? ReadrPageSpread.spineWidth : 0
        let cellWidth = (block - spineWidth) / CGFloat(count)
        let firstX = count == 2 && isRTL ? cellWidth + spineWidth : 0
        let secondX = isRTL ? 0 : cellWidth + spineWidth
        textView.frame = CGRect(x: firstX, y: 0, width: cellWidth, height: bounds.height)
        secondTextView.frame = CGRect(x: secondX, y: 0, width: cellWidth, height: bounds.height)
        spine.frame = CGRect(x: cellWidth, y: 0, width: spineWidth, height: bounds.height)
        secondTextView.isHidden = count == 1
        spine.isHidden = count == 1
    }

    func applyConfig(_ config: TXTViewConfig) {
        fontSize = config.fontSize
        backgroundColor = config.backgroundColor
        pageBody.backgroundColor = config.backgroundColor
        for view in [textView, secondTextView] {
            view.backgroundColor = config.backgroundColor
            view.textColor = config.textColor
            view.tintColor = config.accentColor
            view.textContainerInset = UIEdgeInsets(
                top: ReadrPageSpread.topInset(columns: columns),
                left: ReadrPageSpread.horizontalInset(columns: columns),
                bottom: ReadrPageSpread.bottomInset(columns: columns),
                right: ReadrPageSpread.horizontalInset(columns: columns))
        }
        setNeedsLayout()
    }

    // Let the native text interaction finish without cancelling the container's single tap,
    // as the scrolling text view does. The text takes the first tap on every new page (it puts
    // its caret there), so with UIKit's normal rules every other edge tap turned nothing.
    // Drags and double taps keep those rules, and so do a tap that ends a selection and one on a link.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        guard let tap = gestureRecognizer as? UITapGestureRecognizer, tap.view === self,
              let native = other as? UITapGestureRecognizer, native.numberOfTapsRequired == 1,
              let target = native.view, target.isDescendant(of: textView) || target.isDescendant(of: secondTextView),
              !ReaderTapZoneRouter.isSuppressed() else { return false }
        if highlightHit(tap) != nil { return true }
        return textView.selectedRange.length == 0 && secondTextView.selectedRange.length == 0 && !isOnLink(tap)
    }

    private func isOnLink(_ gesture: UITapGestureRecognizer) -> Bool {
        [textView, secondTextView].contains { view in
            guard !view.isHidden, view.textStorage.length > 0 else { return false }
            var point = gesture.location(in: view)
            guard view.bounds.contains(point) else { return false }
            point.x -= view.textContainerInset.left
            point.y -= view.textContainerInset.top
            let glyph = view.layoutManager.glyphIndex(for: point, in: view.textContainer)
            let rect = view.layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: view.textContainer)
            guard rect.contains(point) else { return false }
            let character = view.layoutManager.characterIndexForGlyph(at: glyph)
            return view.textStorage.attribute(.link, at: character, effectiveRange: nil) != nil
        }
    }

    private func highlightHit(_ gesture: UITapGestureRecognizer) -> ReaderHighlightTapEvent? {
        for (index, view) in [textView, secondTextView].enumerated() where !view.isHidden {
            let point = gesture.location(in: view)
            guard view.bounds.contains(point) else { continue }
            if let event = TXTTextViewBridge.Coordinator.resolveHighlightTap(
                tapPoint: point, in: view, lookup: highlightLookups[index]) {
                return event
            }
        }
        return nil
    }

    @objc func handleContentTap(_ gesture: UITapGestureRecognizer) {
        guard !ReaderTapZoneRouter.isSuppressed() else { return }
        textView.clearSearchHighlight()
        secondTextView.clearSearchHighlight()
        onTemporaryHighlightCleared?()
        if let event = highlightHit(gesture) {
            NotificationCenter.default.post(name: .readerHighlightTapped, object: event,
                userInfo: ReadrReaderEventTarget.userInfo(readerToken: readerToken))
            return
        }
        let location = gesture.location(in: self)
        ReaderTapZoneRouter.dispatch(x: isRTL ? bounds.width - location.x : location.x,
                                    totalWidth: bounds.width, layout: pagedLayout)
    }

    override var canBecomeFirstResponder: Bool { true }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { becomeFirstResponder() }
    }
    override var keyCommands: [UIKeyCommand]? {
        guard textView.selectedRange.length == 0, secondTextView.selectedRange.length == 0 else { return nil }
        let commands = [UIKeyCommand(input: UIKeyCommand.inputRightArrow, modifierFlags: [], action: #selector(turnRight)),
                        UIKeyCommand(input: UIKeyCommand.inputLeftArrow, modifierFlags: [], action: #selector(turnLeft))]
        commands.forEach { $0.wantsPriorityOverSystemBehavior = true }
        return commands
    }

    @objc private func turnRight() { turn(forward: !isRTL) }
    @objc private func turnLeft() { turn(forward: isRTL) }
    private func turn(forward: Bool) {
        // Native text selection keeps arrow-key movement while handles exist.
        guard textView.selectedRange.length == 0, secondTextView.selectedRange.length == 0,
              !ReaderTapZoneRouter.isSuppressed(), pagedLayout == .paged else { return }
        NotificationCenter.default.post(name: forward ? .readerNextPage : .readerPreviousPage, object: nil)
    }

    func animatePageChange(animation: PageTurnAnimation, direction: PageTurnAnimator.Direction,
                           applyContent: () -> Void) {
        guard animation != .none else { applyContent(); return }
        let snapshot = pageBody.snapshotView(afterScreenUpdates: false) ?? UIView()
        snapshot.frame = pageBody.frame
        addSubview(snapshot)
        applyContent()
        PageTurnAnimator.transition(from: snapshot, to: pageBody, animation: animation, direction: direction) {
            Task { @MainActor in snapshot.removeFromSuperview() }
        }
    }
}
#endif
