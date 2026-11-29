// Readr's locator / Show in book footer, extended by the existing VReader
// date, record-kind/color metadata and row action accessory. No state is owned
// here; the supplied jump closure remains guarded by the card's jumpEnabled.
import SwiftUI

struct ReadrAnnotationCardFooter<Metadata: View, Accessory: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let theme: ReaderThemeV2
    let jumpEnabled: Bool
    let showsJump: Bool
    let jumpIdentifier: String
    let onJump: () -> Void
    @ViewBuilder let metadata: () -> Metadata
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    metadata()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) {
                        if showsJump { jumpButton }
                        Spacer(minLength: 0)
                        accessory()
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    metadata()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if showsJump { jumpButton }
                    accessory()
                }
            }
        }
        .padding(.top, 10)
    }

    private var jumpButton: some View {
        Button(action: onJump) {
            Text("Show in book")
                .readrSans(11, relativeTo: .caption)
                .underline()
                .foregroundStyle(ReadrPalette(theme: theme).muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!jumpEnabled)
        .accessibilityIdentifier(jumpIdentifier)
    }
}
