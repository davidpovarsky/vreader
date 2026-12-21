// Purpose: Navigable source card for local retrieval, semantic search, and OCR hits.
// External sources (e.g. MCP) without local locators display an External badge and are non-navigable.

#if canImport(UIKit)
import SwiftUI

struct ChatSourceResultCard: View {
    let provenance: AISourceProvenance
    let theme: ReaderThemeV2
    let onNavigate: (Locator) -> Void

    var body: some View {
        if let locator = provenance.locator {
            Button {
                onNavigate(locator)
            } label: {
                cardBody
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("chatSourceResultCard")
        } else {
            cardBody
                .accessibilityIdentifier("chatSourceResultCardExternal")
        }
    }

    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(headerTitle)
                    .readrSans(11, weight: .semibold, relativeTo: .caption)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)

                Spacer()

                badgeView
            }

            if !provenance.snippet.isEmpty {
                Text(provenance.snippet)
                    .readrSerif(14, relativeTo: .callout)
                    .lineSpacing(4)
                    .foregroundStyle(ReadrPalette(theme: theme).muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(14)
        .background(ReadrPalette(theme: theme).paper)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(ReadrPalette(theme: theme).line, lineWidth: 1)
        )
    }

    private var headerTitle: String {
        // Tools store "Page N" in English; show it localized.
        if let page = provenance.pageIndex, provenance.sourceLabel == "Page \(page + 1)" {
            return String(localized: "Page \(String(page + 1))")
        }
        if let explicit = provenance.sourceLabel, !explicit.isEmpty { return explicit }
        if let chapter = provenance.chapterTitle, !chapter.isEmpty { return chapter }
        if let page = provenance.pageIndex { return String(localized: "Page \(String(page + 1))") }
        return provenance.bookTitle.isEmpty ? String(localized: "Source") : provenance.bookTitle
    }

    @ViewBuilder
    private var badgeView: some View {
        if provenance.isOCRDerived {
                ChatOCRSourceBadge(theme: theme)
        } else if let server = provenance.mcpServerName {
                ChatMCPServerBadge(serverName: server, theme: theme)
        } else {
            Text(provenance.retrievalMethod.defaultBadgeLabel)
                .readrSans(9.5, weight: .medium)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(ReadrPalette(theme: theme).iris.opacity(0.10))
                .foregroundStyle(ReadrPalette(theme: theme).iris)
                .clipShape(Capsule())
        }
    }
}

struct ChatToolResultCard: View {
    let title: String
    let detail: String?
    let iconName: String
    let theme: ReaderThemeV2

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: iconName)
                .readrSans(14, weight: .medium)
                .foregroundStyle(ReadrPalette(theme: theme).iris)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .readrSans(13, weight: .semibold)
                    .foregroundStyle(ReadrPalette(theme: theme).ink)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(ReadrPalette(theme: theme).ink.opacity(0.75))
                }
            }
            Spacer()
        }
        .padding(10)
        .background(ReadrPalette(theme: theme).elevated)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
#endif
