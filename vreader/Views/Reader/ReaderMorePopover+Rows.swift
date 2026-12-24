// Purpose: Row rendering for `ReaderMorePopover` — the bilingual
// cluster group (feature #99), the per-row button (icon chip + label +
// sub-detail + trailing accessory), and the muted-state rule. Split
// from ReaderMorePopover.swift for the ~300-line file budget after the
// feature-99 cluster pushed it over.
//
// @coordinates-with: ReaderMorePopover.swift, ReaderMoreMenuRow.swift,
//   ReaderMoreMenuBilingualContext.swift, ReaderThemeV2.swift

#if canImport(UIKit)
import SwiftUI

extension ReaderMorePopover {

    // MARK: - Bilingual cluster (feature #99)

    /// The accent-tinted group holding the bilingual toggle row + the
    /// Translation settings row (design `BSMorePopover`: radius 12,
    /// accent at ~8%/5% dark/light, inset hairline from x≈54 — the
    /// icon-chip gutter).
    var bilingualClusterGroup: some View {
        VStack(spacing: 0) {
            rowButton(.bilingual)
            rowButton(.translationSettings)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readerMoreBilingualCluster")
    }

    // MARK: - Rows

    func rowButton(_ row: ReaderMoreMenuRow) -> some View {
        let autoTurnAllowed = !isPDF || formatCapabilities?.contains(.autoPageTurn) == true
        let isEnabled = row != .autoTurnPages || autoTurnAllowed
        let active = isEnabled && row.isActive(
            ttsPlaying: ttsPlaying,
            autoTurnOn: autoTurnOn,
            bilingualState: bilingualState
        )
        let sub = isEnabled ? row.subDetail(
            ttsPlaying: ttsPlaying,
            autoTurnOn: autoTurnOn,
            autoTurnInterval: autoTurnInterval,
            bilingualState: bilingualState,
            bilingualContext: bilingualContext
        ) : nil
        let muted = !isEnabled || isMutedRow(row)
        return Button {
            // Native presentation may queue the exact notification before
            // closing. Legacy callers still post immediately, then close.
            // Feature #99: the book key rides every row post so keyed
            // observers (`.readerMoreTranslationSettings`) can filter.
            let notification = self.notification(for: row)
            if let onSelectNotification {
                onSelectNotification(notification)
            } else {
                NotificationCenter.default.post(notification)
            }
            onClose()
        } label: {
            HStack(spacing: 12) {
                iconChip(for: row, active: active, muted: muted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LocalizedStringKey(row.label))
                        .font(.body)
                        .foregroundStyle(ReadrPalette(theme: theme).ink.opacity(muted ? 0.65 : 1.0))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let sub {
                        localizedMoreSubtitle(sub, for: row)
                            .font(.footnote)
                            .foregroundStyle(ReadrPalette(theme: theme).muted)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                if isEnabled { trailingAccessory(for: row) }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(row.accessibilityIdentifier)
    }

    /// Translate fixed menu copy without reinterpreting provider or language values.
    private func localizedMoreSubtitle(_ subtitle: String, for row: ReaderMoreMenuRow) -> Text {
        switch (row, subtitle) {
        case (.autoTurnPages, "Off"):
            return Text("reader.more.autoTurn.off")
        case (.bilingual, "On"):
            return Text("reader.more.bilingual.on")
        case (.readAloud, "Playing \u{00b7} System voice"),
             (.readAloud, "Start text-to-speech"),
             (.bilingual, "Translate inline"),
             (.bilingual, "Configure AI provider first"),
             (.reTranslateChapter, "Re-translate this chapter"):
            return Text(LocalizedStringKey(subtitle))
        default:
            return Text(verbatim: subtitle)
        }
    }

    func notification(for row: ReaderMoreMenuRow) -> Notification {
        let info: [AnyHashable: Any]? = bookFingerprintKey.map { key in
            var values: [AnyHashable: Any] = ["fingerprintKey": key]
            if let bookTitle { values["bookTitle"] = bookTitle }
            return values
        }
        return Notification(name: row.notification, object: nil,
            userInfo: ReadrReaderEventTarget.userInfo(readerToken: readerToken, merging: info))
    }

    /// Whether the row renders with reduced opacity — design §2.3:
    /// the bilingual row's `.unavailable` state uses 40% icon opacity
    /// to signal "disabled but visible (one-tap fix)". No other row
    /// uses this muted state.
    func isMutedRow(_ row: ReaderMoreMenuRow) -> Bool {
        row == .bilingual && bilingualState == .unavailable
    }

    /// 28×28 rounded icon chip. Per the design, an active row lifts
    /// the chip to a faint accent tint; a muted row (bilingual
    /// unavailable) renders at 40% opacity; otherwise it's a neutral
    /// low-contrast fill.
    func iconChip(
        for row: ReaderMoreMenuRow,
        active: Bool,
        muted: Bool
    ) -> some View {
        Image(systemName: row.systemImage)
            .font(.body)
            .symbolVariant(active ? .fill : .none)
            .foregroundStyle(ReadrPalette(theme: theme).ink)
            .frame(width: 28)
            .opacity(muted ? 0.65 : 1.0)
    }

    @ViewBuilder
    func trailingAccessory(for row: ReaderMoreMenuRow) -> some View {
        switch row.trailingControl(
            bilingualState: bilingualState,
            autoTurnOn: autoTurnOn
        ) {
        case .toggle(let on):
            // The row is the button. The switch only shows the state.
            Toggle("", isOn: .constant(on))
                .labelsHidden()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        case .chevron:
            EmptyView()
        case .none:
            EmptyView()
        }
    }
}
#endif
