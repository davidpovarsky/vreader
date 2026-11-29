// Readr acfa21a, App/Views/BookCoverView.swift: the flat rule/title/author jacket.
// Appearance only. VReader's stored cover selection and generated-style model
// remain unchanged; the title selects Readr's deterministic six-color palette.
import SwiftUI

struct ReadrCoverPlaceholder: View {
    let title: String
    let author: String?

    var body: some View {
        GeometryReader { geometry in
            let scale = min(1, geometry.size.width / 150)
            let tint = Self.tint(for: title)
            VStack(alignment: .leading, spacing: 10 * scale) {
                Rectangle()
                    .fill(tint.ink.opacity(0.55))
                    .frame(width: 26 * scale, height: 2 * scale)
                Text(title)
                    .font(.system(size: 15.5 * scale, weight: .semibold, design: .serif))
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .foregroundStyle(tint.ink)
                Spacer(minLength: 0)
                if let author, !author.isEmpty {
                    let usesLatinTypography = Self.usesLatinAuthorTypography(author)
                    Text(usesLatinTypography ? author.uppercased() : author)
                        .font(.system(size: 9.5 * scale))
                        .tracking(usesLatinTypography ? 1.24 * scale : 0)
                        .foregroundStyle(tint.ink.opacity(0.75))
                        .lineLimit(1)
                }
            }
            .padding(14 * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(tint.field)
        }
        .accessibilityHidden(true)
    }

    private static func usesLatinAuthorTypography(_ author: String) -> Bool {
        // Author metadata is free text, unlike BilingualLanguage's known
        // language codes. Keep mixed-script and non-Latin names unmodified;
        // punctuation, digits and combining marks do not change the script.
        author.range(of: #"^[\p{Latin}\P{L}]*$"#, options: .regularExpression) != nil
    }

    static func tint(for title: String) -> (field: Color, ink: Color) {
        let colors: [(UInt32, UInt32)] = [
            (0x2F4356, 0xEDE6D6), (0x584434, 0xF0E7D4),
            (0x3E4A33, 0xEAE8D5), (0x5A3B3B, 0xF1E4DA),
            (0x3B3B55, 0xE8E6F0), (0x6B5A2E, 0xF3EBD3)
        ]
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in title.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        let pair = colors[Int(hash % UInt64(colors.count))]
        return (ReadrDesign.color(pair.0), ReadrDesign.color(pair.1))
    }
}
