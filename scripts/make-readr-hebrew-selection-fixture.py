#!/usr/bin/env python3
"""Generate the Hebrew drag PDF on macOS with the selected Apple SDK.

Usage: ./scripts/make-readr-hebrew-selection-fixture.py /path/readr-hebrew-selection.pdf
"""

import argparse
from pathlib import Path
import platform
import subprocess
import tempfile


SWIFT = r"""
import AppKit
import CoreFoundation
import CoreGraphics
import CoreText
import Foundation
import PDFKit

let authored = ["DragStart", "שָׁלוֹם עוֹלָם", "בְּרֵאשִׁית אוֹר", "DragEnd", "NoteAnchor"]
let expected = authored.prefix(4).joined(separator: "\n")
let pageBox = CGRect(x: 0, y: 0, width: 420, height: 484)
let markerRects = [
    CGRect(x: 16, y: 453, width: 8, height: 8),
    CGRect(x: 388, y: 161, width: 8, height: 8)
]

struct Layout {
    let fontSize: CGFloat
    let baselineStep: CGFloat
    let alignRight: Bool
}

enum FixtureError: LocalizedError {
    case cannotDraw
    case invalidDocument
    case invalidLinks
    case missingHebrewFont
    case incorrectText

    var errorDescription: String? {
        switch self {
        case .cannotDraw: return "Could not create the Core Graphics PDF drawing context"
        case .invalidDocument: return "Could not reopen the generated three-page PDF"
        case .invalidLinks: return "The written PDF lost an internal calibration link"
        case .missingHebrewFont: return "Arial Hebrew and New Peninim were unavailable"
        case .incorrectText: return "PDFKit did not recover the exact authored Hebrew rows from any layout"
        }
    }
}

@MainActor
func render(_ layout: Layout, fontName: String, scratch: URL) throws -> Data {
    guard let font = NSFont(name: fontName, size: layout.fontSize) else {
        throw FixtureError.missingHebrewFont
    }
    var mediaBox = pageBox
    guard let context = CGContext(scratch as CFURL, mediaBox: &mediaBox, nil) else {
        throw FixtureError.cannotDraw
    }
    let rtl = NSMutableParagraphStyle()
    rtl.baseWritingDirection = .rightToLeft

    func draw(_ text: String, at baseline: CGFloat, hebrew: Bool = false) {
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if hebrew { attributes[.paragraphStyle] = rtl }
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: attributes) as CFAttributedString)
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: layout.alignRight ? 326 - width : 112, y: baseline)
        CTLineDraw(line, context)
    }

    context.beginPDFPage(nil)
    // Keep the guard words and both Hebrew rows in one overlapping column.
    // A fixed anchor stops extraction from grouping separated word bounds
    // into parallel columns when it infers the page's reading order.
    for (index, text) in authored.prefix(4).enumerated() {
        draw(text, at: 397 - CGFloat(index) * layout.baselineStep, hebrew: index == 1 || index == 2)
    }
    draw(authored[4], at: 173)
    context.endPDFPage()

    for destination in 2...3 {
        context.beginPDFPage(nil)
        draw("Calibration destination \(destination)", at: 397)
        context.endPDFPage()
    }
    context.closePDF()

    guard let document = PDFDocument(url: scratch),
          let first = document.page(at: 0), document.pageCount == 3 else {
        throw FixtureError.invalidDocument
    }
    for (index, rect) in markerRects.enumerated() {
        guard let target = document.page(at: index + 1) else { throw FixtureError.invalidDocument }
        let annotation = PDFAnnotation(bounds: rect, forType: .link, withProperties: nil)
        annotation.action = PDFActionGoTo(destination: PDFDestination(page: target, at: .zero))
        let border = PDFBorder()
        border.lineWidth = 0
        annotation.border = border
        first.addAnnotation(annotation)
    }
    guard let data = document.dataRepresentation() else { throw FixtureError.invalidDocument }
    return data
}

@MainActor
func nativeText(in data: Data) throws -> String? {
    guard let document = PDFDocument(data: data),
          let first = document.page(at: 0), document.pageCount == 3, first.bounds(for: .mediaBox) == pageBox else {
        throw FixtureError.invalidDocument
    }
    for (index, rect) in markerRects.enumerated() {
        guard first.annotations.contains(where: { annotation in
            let destination = (annotation.action as? PDFActionGoTo)?.destination ?? annotation.destination
            guard let page = destination?.page else { return false }
            return annotation.type == "Link" && annotation.bounds == rect
                && document.index(for: page) == index + 1
        }) else { throw FixtureError.invalidLinks }
    }

    // Reopen the serialized document and use the same public range lookup
    // as the UI test. The expected string is independent of that lookup.
    guard let text = first.string else { return nil }
    let source = text as NSString
    let start = source.range(of: authored[0])
    let end = source.range(of: authored[3])
    let note = source.range(of: authored[4])
    guard start.location != NSNotFound, end.location != NSNotFound, note.location != NSNotFound,
          start.location < end.location, NSMaxRange(end) <= note.location,
          NSMaxRange(note) <= first.numberOfCharacters else { return nil }
    return document.selection(from: first, atCharacterIndex: start.location,
                              to: first, atCharacterIndex: NSMaxRange(end) - 1)?.string
}

@MainActor
func generate(at path: URL, scratch: URL) throws {
    let fonts = ["ArialHebrew", "ArialHebrewScholar", "NewPeninimMT"].filter {
        NSFont(name: $0, size: 26) != nil
    }
    guard !fonts.isEmpty else { throw FixtureError.missingHebrewFont }
    let layouts = [
        Layout(fontSize: 28, baselineStep: 40, alignRight: false),
        Layout(fontSize: 28, baselineStep: 40, alignRight: true),
        Layout(fontSize: 26, baselineStep: 37, alignRight: false),
        Layout(fontSize: 26, baselineStep: 37, alignRight: true)
    ]
    for font in fonts {
        for layout in layouts {
            let data = try render(layout, fontName: font, scratch: scratch)
            let extracted = try nativeText(in: data)
            if let extracted, extracted.utf16.elementsEqual(expected.utf16) {
                try data.write(to: path, options: .atomic)
                print("PDFKit verified the exact source UTF-16, three pages, and both calibration links")
                print("Wrote \(path.path) using \(font), \(layout.fontSize) pt")
                return
            }
            let native = extracted?.debugDescription ?? "<no complete native range>"
            print("\(font) \(layout.fontSize)pt, \(layout.baselineStep)pt leading, right aligned \(layout.alignRight): \(native)")
        }
    }
    throw FixtureError.incorrectText
}

do {
    try generate(at: URL(fileURLWithPath: CommandLine.arguments[1]),
                 scratch: URL(fileURLWithPath: CommandLine.arguments[2]))
} catch {
    FileHandle.standardError.write(Data("Fixture generation failed: \(error.localizedDescription)\n".utf8))
    exit(1)
}
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    options = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("macOS is required to render with Core Text and verify with PDFKit")

    with tempfile.TemporaryDirectory(prefix="readr-hebrew-pdf-") as directory:
        source = Path(directory, "GenerateFixture.swift")
        source.write_text(SWIFT, encoding="utf-8")
        scratch = source.with_suffix(".pdf")
        result = subprocess.run([
            "xcrun", "--sdk", "macosx", "swift", "-swift-version", "6",
            str(source), str(options.output.resolve()), str(scratch),
        ])
        return result.returncode


if __name__ == "__main__":
    raise SystemExit(main())
