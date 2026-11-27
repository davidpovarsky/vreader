// Purpose: The Chat scope menu — the popover that opens upward from the context
// bar's scope chip (Feature #86 WI-3, design #1455). Four rows (Section / Chapter
// / Book so far / Whole book), each with a radio check, a one-line descriptor, a
// token estimate, and — for Whole book — an "On-demand" tag. The footer is
// spoiler-aware: Whole book warns it can reference pages ahead.
//
// @coordinates-with: ChatContextBar.swift, ChatContextScope.swift,
//   ChatContextScope+Menu.swift, ReaderThemeV2.swift,
//   `dev-docs/designs/vreader-fidelity-v1/project/chat-context-artboards.jsx`

#if canImport(UIKit)
import SwiftUI

/// The Chat context-scope selection menu (popover).
struct ChatScopeMenu: View {
    let selected: ChatContextScope
    let theme: ReaderThemeV2
    /// Picked a scope row.
    let onSelect: (ChatContextScope) -> Void

    static func rowIdentifier(_ scope: ChatContextScope) -> String {
        "chatScopeRow.\(scope.rawValue)"
    }

    /// All four scopes. WI-5 added the on-demand Whole-book row now that its
    /// retrieval + armed/reading/ready states exist (it was filtered out in WI-3
    /// to avoid offering whole-book before retrieval was built).
    static let menuScopes: [ChatContextScope] = ChatContextScope.allCases

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().overlay(ReadrPalette(theme: theme).line)
            VStack(spacing: 0) {
                // WI-3 ships the three synchronous scopes only. The on-demand
                // Whole-book row lands in WI-5 together with its retrieval +
                // armed/reading/ready states — so the menu never offers whole-book
                // (with its spoiler-aware copy) while requests would silently use a
                // narrower slice (Gate-4 High).
                ForEach(Self.menuScopes, id: \.self) { scope in
                    row(scope)
                }
            }
            .padding(.vertical, 4)
            Divider().overlay(ReadrPalette(theme: theme).line)
            footer
        }
        .frame(width: 286)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ReadrPalette(theme: theme).elevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(ReadrPalette(theme: theme).line, lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(theme.isDark ? 0.5 : 0.18), radius: 18, y: 8)
        .accessibilityIdentifier("chatScopeMenu")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Chat context")
                .font(ReadrDesign.serif(17, weight: .semibold, relativeTo: .headline))
                .foregroundStyle(ReadrPalette(theme: theme).ink)
            Text("How much of the book the assistant reads")
                .font(ReadrDesign.sans(11.5))
                .foregroundStyle(ReadrPalette(theme: theme).muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    @ViewBuilder
    private func row(_ scope: ChatContextScope) -> some View {
        let isSelected = scope == selected
        Button { onSelect(scope) } label: {
            HStack(alignment: .top, spacing: 10) {
                radio(isSelected)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text(scope.displayName)
                            .font(ReadrDesign.sans(14, weight: .semibold))
                            .foregroundStyle(ReadrPalette(theme: theme).ink)
                        if scope.isOnDemand {
                            Text("ON-DEMAND")
                                .font(ReadrDesign.sans(9.5, weight: .bold))
                                .tracking(0.4)
                                .foregroundStyle(ReadrPalette(theme: theme).iris)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color(onDemandTagFill)))
                        }
                    }
                    Text(scope.menuDescription)
                        .font(ReadrDesign.sans(12))
                        .foregroundStyle(ReadrPalette(theme: theme).muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                Text(scope.tokenEstimate)
                    .font(ReadrDesign.sans(11))
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(isSelected ? Color(selectedRowFill) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(Self.rowIdentifier(scope))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func radio(_ isSelected: Bool) -> some View {
        ZStack {
            Circle()
                .fill(isSelected ? ReadrPalette(theme: theme).iris : .clear)
                .overlay(
                    Circle().stroke(
                        isSelected ? .clear : ReadrPalette(theme: theme).line, lineWidth: 1.5
                    )
                )
            if isSelected {
                Image(systemName: "checkmark")
                    .font(ReadrDesign.sans(9, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 18, height: 18)
        .padding(.top, 1)
    }

    private var footer: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "info.circle")
                .font(ReadrDesign.sans(12))
                .foregroundStyle(ReadrPalette(theme: theme).muted)
            Text(ChatContextScope.menuFooter(forSelected: selected))
                .font(ReadrDesign.sans(11.5))
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var selectedRowFill: UIColor {
        theme.isDark
            ? UIColor(ReadrPalette(theme: theme).iris).withAlphaComponent(0.12)
            : UIColor(ReadrPalette(theme: theme).iris).withAlphaComponent(0.05)
    }

    private var onDemandTagFill: UIColor {
        theme.isDark
            ? UIColor(ReadrPalette(theme: theme).iris).withAlphaComponent(0.16)
            : UIColor(ReadrPalette(theme: theme).iris).withAlphaComponent(0.08)
    }
}
#endif
