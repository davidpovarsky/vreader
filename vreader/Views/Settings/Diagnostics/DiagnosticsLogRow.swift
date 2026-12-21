// Derived from Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc; MPL-2.0. See docs/third-party/Yuedu-LICENSE.txt.
// Adapted from Modules/Features/Settings/DiagnosticsRowViews.swift (DiagnosticEntryRow).
// The host expands one entry at a time and offers "Copy entry" on it.

import SwiftUI

struct DiagnosticsLogRow: View {
    let entry: DiagnosticsLogEntry
    let isExpanded: Bool
    let onTap: () -> Void
    let onCopy: () -> Void

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            summary
                .contentShape(Rectangle())
                .onTapGesture(perform: onTap)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)

            if isExpanded {
                Button(action: onCopy) {
                    Label("Copy entry", systemImage: "doc.on.doc")
                        .font(DSFont.subheadline)
                        .frame(minHeight: DSLayout.minimumTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("diagnosticsCopyEntry")
            }
        }
        .padding(.vertical, DSSpacing.xs)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                // Severity is carried by symbol + colour + the text below, never by colour alone.
                Image(systemName: symbolName)
                    .font(DSFont.footnote)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)

                Text(entry.message)
                    .font(DSFont.subheadline)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineLimit(isExpanded ? nil : 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: DSSpacing.sm) {
                Text(entry.level.exportTag)
                    .foregroundStyle(tint)
                if !entry.category.isEmpty {
                    Text(entry.category)
                }
                Text(Self.timeFormatter.string(from: entry.date))
                    .monospacedDigit()
                Spacer(minLength: 0)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .accessibilityHidden(true)
            }
            .font(DSFont.caption)
            .foregroundStyle(DSColor.textSecondary)
        }
    }

    private var symbolName: String {
        switch entry.level {
        case .debug, .undefined: return "point.3.connected.trianglepath.dotted"
        case .info:              return "info.circle"
        case .notice:            return "eye"
        case .error:             return "xmark.octagon"
        case .fault:             return "exclamationmark.octagon.fill"
        }
    }

    private var tint: Color {
        switch entry.level.viewerTint {
        case .error:   return DSColor.destructive
        case .info:    return DSColor.accent
        case .neutral: return DSColor.textSecondary
        }
    }
}
