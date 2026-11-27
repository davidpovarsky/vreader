// Purpose: Compact badge visually distinguishing remote external MCP server sources.

#if canImport(UIKit)
import SwiftUI

struct ChatMCPServerBadge: View {
    let serverName: String
    var theme: ReaderThemeV2 = .paper

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "network")
                .font(ReadrDesign.sans(9))
            Text(serverName)
                .font(ReadrDesign.sans(10, weight: .medium))
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(ReadrPalette(theme: theme).iris.opacity(0.10))
        .foregroundStyle(ReadrPalette(theme: theme).iris)
        .clipShape(Capsule())
    }
}

struct ChatOCRSourceBadge: View {
    var theme: ReaderThemeV2 = .paper

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "doc.viewfinder")
                .font(ReadrDesign.sans(9))
            Text("OCR")
                .font(ReadrDesign.sans(10, weight: .semibold))
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(ReadrPalette(theme: theme).iris.opacity(0.10))
        .foregroundStyle(ReadrPalette(theme: theme).iris)
        .clipShape(Capsule())
    }
}

struct ChatToolErrorRow: View {
    let errorMessage: String
    let theme: ReaderThemeV2

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
            Text(errorMessage)
                .font(.caption2)
                .foregroundStyle(ReadrPalette(theme: theme).ink.opacity(0.8))
            Spacer()
        }
        .padding(8)
        .background(Color.orange.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
#endif
