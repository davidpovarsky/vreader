// Adapted from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
import SwiftUI
struct HomeSectionEntry: Identifiable {
    let section: HomeSection
    /// The section as the home draws it, and its card too, the same books (maintainer,
    /// 2026-10-22); nil for a hidden one.
    let homeGroup: HomeSectionGroup?
    /// Its place in `HomePage.editableSections`, for 上移 and 下移; nil for one 編輯首頁 does not list.
    let editableIndex: Int?

    var id: UUID { section.id }

    /// The home gives it room: drawn, and not loaded with nothing in it.
    var isOnHome: Bool {
        homeGroup.map { !$0.isSettledEmpty } ?? false
    }
}

extension EnvironmentValues {
    /// How far 編輯首頁's morph has come: 0 on the home, 1 in the editor, and every frame between.
    @Entry var homeEditProgress: Double = 0
    /// The section 編輯首頁's long press lifts, wherever it starts in its card; nil on the home.
    @Entry var homeSectionDrag: HomeSectionDrag? = nil
    /// The width the home lays its sections out in, which its sideways rows size their cards from
    /// (`homeSidewaysCardWidth`) and 固定封面網格, 一大四小 and 色帶 their covers (`HomeSectionCards`);
    /// 呈現方式's gallery hands down its own. Nil elsewhere, and before the page has a width.
    @Entry var homeRowWidth: CGFloat? = nil
}

/// What a long press lifts in 編輯首頁: a section, by its id, with its name under the finger.
struct HomeSectionDrag: Equatable, Sendable {
    let id: UUID
    let title: String
}

extension View {
    /// A button, menu or long press in a home row, off in 編輯首頁: there a long press on it drags
    /// its section (`homeSectionDrag`) and a tap opens the section's form (`HomeSectionEditGestures`),
    /// while the row still swipes. Each control by itself, not the row: a row off as a whole does
    /// not scroll either, and a drag laid over the whole row takes its swipe.
    func homeRowControl() -> some View {
        modifier(HomeRowControl())
    }

    /// 編輯首頁's long press, over the view: it lifts the section, which a card it is dropped on
    /// takes the place of (`HomeSectionEditGestures`). Nothing on the home, which drags nothing;
    /// only the overlay comes and goes, so the view under it stays the same view.
    fileprivate func homeSectionDragSource(_ drag: HomeSectionDrag?, in shape: some Shape) -> some View {
        overlay {
            if let drag {
                Color.clear
                    .contentShape(shape)
                    .draggable(drag.id.uuidString) {
                        Text(drag.title).font(DSFont.headline).padding(DSSpacing.md)
                    }
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct HomeRowControl: ViewModifier {
    /// Only 編輯首頁 has one.
    @Environment(\.homeSectionDrag) private var drag

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(drag == nil)
            // Inside the row's scroll view, which still takes the finger that moves.
            .homeSectionDragSource(drag, in: Rectangle())
    }
}

extension View {
    /// 編輯首頁's morph as one number for every section under it (`homeEditProgress`), animated
    /// with `isEditing`. Held here, once: a row the lazy stack makes during the morph reads where
    /// it has come, where one animating its own would start at its end.
    func homeEditMorph(_ isEditing: Bool) -> some View {
        modifier(HomeEditMorph(progress: isEditing ? 1 : 0))
    }
}

private struct HomeEditMorph: ViewModifier, Animatable {
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.environment(\.homeEditProgress, progress)
    }
}

/// One section of the home, the same view in and out of 編輯首頁, so the switch morphs it into
/// its card and back (maintainer, 2026-10-21) rather than cutting from one to the other: the
/// mark slides in beside it, the card fills in under it, and the row keeps its identity — its
/// carousel's place, and the load it already ran.
struct HomeSectionSlot<RowContent: View>: View {
    let entry: HomeSectionEntry
    let isEditing: Bool
    /// The home's width, which the row keeps in its card; 0 until the home has measured it.
    let pageWidth: CGFloat
    /// How many sections 編輯首頁 lists: 下移.
    let count: Int
    let openSettings: (UUID) -> Void
    let rowContent: (HomeSectionGroup) -> RowContent
    @ObservedObject private var pageStore = HomePageStore.shared

    init(entry: HomeSectionEntry, isEditing: Bool, pageWidth: CGFloat, count: Int,
         openSettings: @escaping (UUID) -> Void, @ViewBuilder rowContent: @escaping (HomeSectionGroup) -> RowContent) {
        self.entry = entry
        self.isEditing = isEditing
        self.pageWidth = pageWidth
        self.count = count
        self.openSettings = openSettings
        self.rowContent = rowContent
    }

    private var section: HomeSection { entry.section }

    var body: some View {
        let title = section.editorTitle()
        let index = entry.editableIndex ?? 0
        content(title)
            .modifier(HomeSectionMorph(isEditing: isEditing, pageWidth: pageWidth, isOnHome: entry.isOnHome,
                                       isOnEditor: entry.editableIndex != nil,
                                       ownsGround: entry.homeGroup?.drawsColorBand ?? false,
                                       mark: toggle(title), surface: editingSurface(title),
                                       gestures: HomeSectionEditGestures(
                                           isEditing: isEditing, open: { openSettings(section.id) },
                                           drop: { pageStore.moveEditableSection($0, to: index) })))
            .environment(\.homeSectionDrag, isEditing ? HomeSectionDrag(id: section.id, title: title) : nil)
    }

    /// The row, the same in its card, drawn as the home draws it: down the page where the home
    /// reads it down the page (maintainer, 2026-11-16: 「豎著展示的欄目…編輯介面為什麼是強制橫排」,
    /// in place of 2026-10-27's one row swiped sideways for every section). A section the home
    /// gives no room, hidden or with nothing to draw, has its name in its card, so it is not blank.
    @ViewBuilder
    private func content(_ title: String) -> some View {
        if entry.isOnHome, let group = entry.homeGroup {
            rowContent(group)
        } else {
            Text(title)
                .font(DSFont.title2.weight(.bold))
                .foregroundStyle(DSColor.textSecondary)
                .padding(.horizontal, DSSpacing.lg)
                // The card's grey under it takes the tap and the long press.
                .allowsHitTesting(false)
        }
    }

    private func toggle(_ title: String) -> some View {
        Button {
            pageStore.edit { $0.setEnabled(!section.isEnabled, section: section.id) }
        } label: {
            Image(systemName: section.isEnabled ? "checkmark.circle.fill" : "circle")
                .font(DSFont.title2)
                .foregroundStyle(section.isEnabled ? DSColor.textPrimary : DSColor.textTertiary)
                .frame(width: DSLayout.minimumTapTarget, height: DSLayout.minimumTapTarget)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(yueduSourceLocalized(section.isEnabled ? "狀態：顯示" : "已隱藏"))
        .accessibilityIdentifier("homeEditor.toggle.\(section.id.uuidString)")
    }

    /// The card for VoiceOver while the home is edited, over the row: 設定, 上移 and 下移. Not for
    /// the finger, which swipes the row under it, taps the card (`HomeSectionEditGestures`) and
    /// drags it from anything in it (`homeSectionDrag`).
    private func editingSurface(_ title: String) -> some View {
        let index = entry.editableIndex ?? 0
        return Color.clear
            .contentShape(HomeSectionFrame())
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(yueduSourceLocalized("設定"))
            .accessibilityAction { openSettings(section.id) }
            .accessibilityAction(named: yueduSourceLocalized("上移")) {
                if index > 0 { pageStore.moveEditableSection(section.id, to: index - 1) }
            }
            .accessibilityAction(named: yueduSourceLocalized("下移")) {
                if index < count - 1 { pageStore.moveEditableSection(section.id, to: index + 1) }
            }
            .accessibilityIdentifier("homeEditor.section.\(section.id.uuidString)")
    }
}

/// 編輯首頁's tap and drop on a section's card, round its row: a tap anywhere in it opens the
/// section's form, and a section dragged onto it (`homeSectionDrag`) takes its place. On the card
/// itself, an ancestor of the row's scroll view, so the row still swipes (maintainer, 2026-10-28:
/// 「要能用手指左右滑，點一下照樣進欄目表單、長按照樣拖曳排序」); laid over the row, the old surface
/// took every touch. Masked off on the home, whose rows take their touches as they always did. Not
/// off by `isEnabled`, which also took the home's section names their long-press menus, and no
/// `isEnabled` set back under the card returned them (UI tests, iOS 27 simulator); nor by an `if`,
/// which would make the row another view and lose its carousel's place and the load it ran.
private struct HomeSectionEditGestures: ViewModifier {
    let isEditing: Bool
    let open: () -> Void
    /// Puts the dragged section where this one is.
    let drop: (UUID) -> Void

    func body(content: Content) -> some View {
        content
            .contentShape(.interaction, HomeSectionFrame())
            // A shelf's embedded scroll view also receives the touch, including
            // a tap between its covers. Keep its swipe and drag recognizers active.
            .simultaneousGesture(TapGesture().onEnded(open), including: isEditing ? .all : .subviews)
            .dropDestination(for: String.self) { items, _ in
                guard isEditing, let dragged = items.first.flatMap(UUID.init(uuidString:)) else { return false }
                drop(dragged)
                return true
            }
    }
}

/// A section's card as far into 編輯首頁 as the morph has come (`homeEditProgress`): the mark
/// beside it, its margins, width, fill and clip, and its room on the home, all worked out again on
/// every frame. Laid out once, at the morph's end, the home's lazy stack chose the rows to draw from
/// where they would end while the page still showed where they had been; on the way out, a home a
/// screen shorter than its editor ended above the page's offset, and every row was gone (the
/// maintainer's device, which stayed blank; iOS 27 simulator with ten hidden sections).
private struct HomeSectionMorph<Mark: View, Surface: View, Gestures: ViewModifier>: ViewModifier {
    let isEditing: Bool
    let pageWidth: CGFloat
    let isOnHome: Bool
    let isOnEditor: Bool
    /// 色帶書架's band is the section's ground, from the section before it to the one after: no
    /// shade, and no room over or under it.
    let ownsGround: Bool
    let mark: Mark
    let surface: Surface
    let gestures: Gestures
    @Environment(\.homeEditProgress) private var progress
    @Environment(\.homeSectionDrag) private var drag

    /// The mark and the gap after it.
    private static var markWidth: CGFloat { DSLayout.minimumTapTarget + DSSpacing.sm }

    func body(content: Content) -> some View {
        let edited = CGFloat(progress)
        let width = pageWidth > 0 ? pageWidth : nil
        // From its room on the home to its room in the editor; whole in both, never a rounding off.
        let presence: CGFloat = switch (isOnHome, isOnEditor) {
        case (true, true): 1
        case (false, false): 0
        case (true, false): 1 - edited
        case (false, true): edited
        }
        // To the screen's trailing edge, which cuts the card and its row (`HomeSectionFrame`).
        let cardWidth = width.map { $0 - Self.markWidth * edited }
        // Kept, at no height, where it has no room. Left out of the home until the morph, the ten
        // hidden sections joined the lazy stack all at once as it began, and its guess at the rows it
        // had not reached grew by 811 points: the page went after that end and the rows flew off
        // the screen (iOS 27 simulator).
        HomeSectionPresence(presence: presence) {
            content
                // The home's width in its card too: the mark moves the row aside and the card cuts
                // it at its edge. Laid out in the card's own width, the row shrank — a carousel's
                // cards, a grid's covers, a synopsis's lines (maintainer, 2026-10-21 and 2026-10-22).
                .frame(width: width, alignment: .leading)
                .environment(\.homeRowWidth, width)
                // In 編輯首頁 the card is one element, the surface over it.
                .accessibilityHidden(onlyWhen: isEditing || presence < 1)
                .padding(.vertical, DSSpacing.lg * edited)
                .frame(width: cardWidth, alignment: .leading)
                .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
                .background {
                    // Where the row draws nothing — its margins, its skeleton, a hidden section's
                    // name — the long press starts on the grey.
                    HomeSectionFrame()
                        .fill(DSColor.homeEditorFrame.opacity(edited))
                        .homeSectionDragSource(isOnHome ? drag : nil, in: HomeSectionFrame())
                }
                // An empty section has no interactive shelf. Put its original
                // drag source above the hit shape so the placeholder can lift.
                .homeSectionDragSource(isOnHome ? nil : drag, in: HomeSectionFrame())
                // The sideways rows draw past their bounds (`scrollClipDisabled`): the card cuts
                // them at its edge; on the home the cut is past the screen's.
                .modifier(HomeSectionCut(home: 1 - edited, rowWidth: width ?? 0))
                .modifier(gestures)
                .overlay {
                    if isEditing { surface.accessibilityHidden(presence < 1) }
                }
                .padding(.leading, Self.markWidth * edited)
                .overlay(alignment: .leading) {
                    // Only from the morph on: on the home, off the screen, a mark is a button for
                    // nothing, one for every section, the hidden ones' too.
                    if edited > 0 {
                        mark
                            .offset(x: -Self.markWidth * (1 - edited))
                            .opacity(edited)
                            .allowsHitTesting(isEditing)
                            .accessibilityHidden(!isEditing || presence < 1)
                    }
                }
                // The gap to the next section, going with the section's room: on the home the room
                // over its name and under its row, inside its ground; in 編輯首頁 the gap between
                // the cards. By the morph's progress, as every size here (`HomeSectionMorph`).
                .padding(.top, ownsGround ? 0 : DSSpacing.xl * (1 - edited))
                .padding(.bottom, ownsGround ? DSSpacing.xxl * edited : DSSpacing.xxl)
                .background { HomeSectionShade().opacity(ownsGround ? 0 : 1 - edited) }
        }
        .clipShape(HomeSectionPresenceClip(clips: presence < 1))
        .allowsHitTesting(presence == 1)
        // Hidden where it has no room by the content, mark and surface themselves. Said out here
        // as well, its `false` won over theirs: 編輯首頁's rows and, after 完成, the marks were
        // still VoiceOver elements under the cards (iOS 27 simulator).
    }
}

extension View {
    /// Hidden from VoiceOver while `hides`, and nothing said otherwise: `accessibilityHidden(false)`
    /// over a view overrode the `accessibilityHidden(true)` inside it (iOS 17.5 and 27 simulators),
    /// so around a row it brought back what the row hides — a symbol read out by its name.
    @ViewBuilder
    func accessibilityHidden(onlyWhen hides: Bool) -> some View {
        if #available(iOS 18, *) {
            accessibilityHidden(true, isEnabled: hides)
        } else {
            // iOS 17 has only the one that always says. A container between keeps its `false` off
            // what is inside; a modifier, so the view keeps its identity as `hides` changes.
            accessibilityElement(children: .contain).accessibilityHidden(hides)
        }
    }
}

/// 編輯首頁's frame round a section, as the maintainer's reference draws it (2026-10-27): a grey
/// card with its leading corners rounded and its trailing side run off the screen's edge, its
/// row cut there with it. The section is drawn on the grey as on the home, so its own white
/// cards stand apart from the frame; a white frame round them read as one white card.
private struct HomeSectionFrame: Shape {
    /// Past the rect on every side: the home cuts nothing.
    var outset: CGFloat = 0
    /// The side the system's vertical bar stands on, and how far the cut goes out toward it.
    var barEdge: HorizontalEdge? = nil
    var barReach: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var frame = rect.insetBy(dx: -outset, dy: -outset)
        switch barEdge {
        case .leading:
            frame.origin.x -= barReach
            frame.size.width += barReach
        case .trailing:
            frame.size.width += barReach
        case nil:
            break
        }
        // The trailing corners past the screen's edge, where the card ends.
        frame.size.width += DSRadius.xxl
        return RoundedRectangle(cornerRadius: DSRadius.xxl, style: .continuous).path(in: frame)
    }
}

/// Where a section's sideways row is cut: at the card in 編輯首頁 (`home` 0), past the screen's
/// edge on the home (`home` 1). A margin past the row is past the screen everywhere but beside
/// a folded iPhone Duo's status bar, where the screen's edge is some 84pt out and the cut showed
/// down the middle of that strip (FB-202): toward that bar the cut is a row's width out.
private struct HomeSectionCut: ViewModifier {
    let home: CGFloat
    let rowWidth: CGFloat

    func body(content: Content) -> some View {
        content.clipShape(HomeSectionFrame(outset: DSSpacing.xxl * home))
    }
}

/// A section's ground on the home (maintainer, 2026-11-14, after Apple Books' store, whose
/// sections run from white at the head to #EEEEEE at the foot): nothing at its head, deepening to
/// `DSColor.homeSectionShade` at its foot, so the next section, clear again, stands apart from it.
/// Over the page, whose colour or theme picture shows through. Decoration: nothing to VoiceOver,
/// nothing to the finger.
private struct HomeSectionShade: View {
    var body: some View {
        LinearGradient(colors: [DSColor.homeSectionShade.opacity(0), DSColor.homeSectionShade],
                       startPoint: .top, endPoint: .bottom)
            // Across a folded iPhone Duo's status bar side too, as the page is (FB-202).
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Its content's height times `presence`, drawn from the top.
private struct HomeSectionPresence: Layout {
    let presence: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let size = subviews.first?.sizeThatFits(proposal) else { return .zero }
        return CGSize(width: size.width, height: size.height * presence)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
}

/// What a section going to or from nothing cuts at its top and bottom. Nothing sideways, where its
/// rows draw past their bounds, and nothing at all at full height, where its covers' shadows do.
private struct HomeSectionPresenceClip: Shape {
    let clips: Bool

    func path(in rect: CGRect) -> Path {
        Path(clips ? rect.insetBy(dx: -rect.width, dy: 0) : rect.insetBy(dx: -rect.width, dy: -rect.height))
    }
}

extension HomePageStore {
    /// Puts a section where the card at `target` of `HomePage.editableSections` is now.
    func moveEditableSection(_ id: UUID, to target: Int) {
        guard let sections = page?.editableSections,
              let from = sections.firstIndex(where: { $0.id == id }), sections.indices.contains(target), from != target else { return }
        edit { $0.moveEditable(fromOffsets: IndexSet(integer: from), toOffset: target > from ? target + 1 : target) }
    }
}

extension View {
    /// Deleting a section asks first.
    func homeSectionDeleteConfirmation(isPresented: Binding<Bool>, title: String,
                                       delete: @escaping () -> Void) -> some View {
        confirmationDialog(String(format: yueduSourceLocalized("刪除「%@」？"), title), isPresented: isPresented,
                           titleVisibility: .visible) {
            Button(yueduSourceLocalized("刪除"), role: .destructive, action: delete)
            Button(yueduSourceLocalized("取消"), role: .cancel) {}
        }
    }
}

