// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// Settings components from Modules/SharedUI/Components/Components.swift (DSSettingsRow,
// IconConsistentLabelStyle, DSCapsuleLabel, DSChip), RootTabTitle.swift, SoftScrollEdgeStyle.swift
// and the empty state of Features/Settings/ReplaceRuleListView.swift, in the classic
// (no custom theme) appearance. Paywall locks and theme artwork are not carried over.

import SwiftUI

/// Settings row with icon, title, optional detail, and chevron.
struct DSSettingsRow: View {
    let icon: String
    let title: String
    var detail: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: icon)
                    .foregroundStyle(DSColor.textPrimary)
                    .labelStyle(IconConsistentLabelStyle())
                Spacer()
                if let detail {
                    Text(detail)
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                }
                // `forward` rather than upstream's `right`: the app also runs right to left.
                Image(systemName: "chevron.forward")
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
    }
}

struct IconConsistentLabelStyle: LabelStyle {
    /// Off for a row whose title carries its own colour, so its symbol matches the title.
    var themesIcon = true

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            themedIcon(configuration.icon)
            configuration.title
        }
    }

    @ViewBuilder
    private func themedIcon(_ icon: Configuration.Icon) -> some View {
        let sized = icon
            .font(DSFont.fixed(size: 17, weight: .medium))
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
        if themesIcon {
            sized.foregroundStyle(.tint)
        } else {
            sized
        }
    }
}

/// The capsule every chip and filter in a bar is drawn as.
struct DSCapsuleLabel: View {
    let title: String
    var systemImage: String? = nil
    var trailingSystemImage: String? = nil
    var isSelected = false
    /// On a card: a plain gray fill when not selected.
    var onCard = false
    /// A value after the title on the same line, in the secondary colour.
    var detail: String? = nil

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
            }
            Text(title)
            if let detail {
                Text(detail)
                    .fontWeight(.regular)
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? DSColor.textOnFixedFill : DSColor.textSecondary)
            }
            if let trailingSystemImage {
                Image(systemName: trailingSystemImage)
                    .font(DSFont.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
        }
        .lineLimit(1)
        // Chips always sit in a horizontal scroll view, so none is cut short.
        .fixedSize(horizontal: true, vertical: false)
        .font(DSFont.subheadline.weight(.medium))
        .foregroundStyle(isSelected ? DSColor.textOnFixedFill : DSColor.textPrimary)
        .padding(.horizontal, DSSpacing.md)
        .frame(minHeight: 36)
        .background {
            Capsule().fill(
                isSelected ? DSColor.accent : (onCard ? DSColor.neutralControlFill : DSColor.surface)
            )
        }
        .contentShape(Capsule())
    }
}

/// Selectable chip button for filter and sort bars.
struct DSChip: View {
    let title: String
    let isSelected: Bool
    var systemImage: String? = nil
    var trailingSystemImage: String? = nil
    var detail: String? = nil
    var onCard = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DSCapsuleLabel(
                title: title,
                systemImage: systemImage,
                trailingSystemImage: trailingSystemImage,
                isSelected: isSelected,
                onCard: onCard,
                detail: detail
            )
            // The capsule is 36pt, as upstream; the target around it is 44pt.
            .frame(minHeight: DSLayout.minimumTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// An empty list's symbol, message and one bordered action.
struct YueduSettingsEmptyState: View {
    let icon: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let actionTitle: LocalizedStringKey
    let actionIdentifier: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: DSSpacing.lg) {
            Image(systemName: icon)
                .font(DSFont.fixed(size: 48))
                .foregroundStyle(DSColor.textSecondary)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(DSColor.textSecondary)
            Text(message)
                .font(DSFont.footnote)
                .foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(actionTitle, action: action)
                .buttonStyle(.bordered)
                .accessibilityIdentifier(actionIdentifier)
        }
        .padding(DSSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A tab root's title: large and bold at the leading end of the navigation bar, which
/// slides away as the page scrolls down. The bar's own title stays set but hidden, because
/// pushed pages' back buttons read it.
struct YueduSettingsRootTitle: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(title)
                        .font(DSFont.largeTitle.weight(.bold))
                        .foregroundStyle(DSColor.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                        .dynamicTypeSize(...DynamicTypeSize.large)
                        .accessibilityShowsLargeContentViewer()
                        .accessibilityAddTraits(.isHeader)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)
    }
}

extension View {
    /// Upstream's `softScrollEdges()` + `themedAppSurface(for: .settings)` with no theme.
    func yueduSettingsSurface() -> some View {
        scrollEdgeEffectStyle(.soft, for: .all)
            .scrollContentBackground(.hidden)
            .background { DSColor.groupedBackground.ignoresSafeArea() }
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(DSColor.accent)
    }

    /// The card of upstream's statistics page.
    func yueduSettingsCard() -> some View {
        padding(DSSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.lg))
    }

    /// Upstream's `dsSectionFooter()`.
    func yueduSettingsFooter() -> some View {
        font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
    }
}
