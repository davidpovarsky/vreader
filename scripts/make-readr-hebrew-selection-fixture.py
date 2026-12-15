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

// Author the same Hebrew words with stacked marks in Quartz extraction order.
// These sequences are canonically equivalent to שָׁלוֹם and בְּרֵאשִׁית.
let lineOne = "ש\u{05C1}\u{05B8}לוֹם עוֹלָם"
let lineTwo = "ב\u{05BC}\u{05B0}רֵאש\u{05C1}\u{05B4}ית אוֹר"
let pages = CommandLine.arguments[3] == "pages"
let columns = CommandLine.arguments[3] == "columns"
let authored = ["DragStart", lineOne, lineTwo, "DragEnd", "NoteAnchor"]
let expected = authored.prefix(4).joined(separator: "\n")
let pageBox = CGRect(x: 0, y: 0, width: 420, height: pages ? 310 : 484)
let markers = [
    (name: "CalibrationPage2", bounds: CGRect(x: 16, y: pages ? 280 : 453, width: 8, height: 8)),
    (name: "CalibrationPage3", bounds: CGRect(x: 388, y: 161, width: 8, height: 8))
]

enum FixtureError: LocalizedError {
    case cannotDraw
    case invalidDocument
    case invalidLink(Int)
    case missingFont
    case incorrectText(String?)

    var errorDescription: String? {
        switch self {
        case .cannotDraw: return "Could not create the Core Graphics PDF drawing context"
        case .invalidDocument: return "Could not reopen the generated three-page PDF"
        case .invalidLink(let page): return "The written PDF lost the calibration link to page \(page)"
        case .missingFont: return "Helvetica Neue is unavailable"
        case .incorrectText(let text):
            return "PDFKit did not recover the exact authored Hebrew rows. Observed \(text?.debugDescription ?? "<no complete native range>")"
        }
    }
}

@MainActor
func render(at path: URL) throws {
    guard let font = NSFont(name: "HelveticaNeue", size: columns ? 22 : 28) else { throw FixtureError.missingFont }
    var mediaBox = pageBox
    guard let context = CGContext(path as CFURL, mediaBox: &mediaBox, nil) else {
        throw FixtureError.cannotDraw
    }
    let rtl = NSMutableParagraphStyle()
    rtl.baseWritingDirection = .rightToLeft

    func draw(_ text: String, at baseline: CGFloat, x: CGFloat = 112, hebrew: Bool = false) {
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .ligature: 0]
        if hebrew { attributes[.paragraphStyle] = rtl }
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: attributes) as CFAttributedString)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: x, y: baseline)
        CTLineDraw(line, context)
    }

    context.beginPDFPage(nil)
    // Write the links in Quartz itself so both named destinations survive a
    // reopen with their pages. The link rectangles are outside all text.
    for marker in markers {
        context.setDestination(marker.name as CFString, for: marker.bounds)
    }
    // PDFKit on the supported OS reads these blocks from left to right.
    // Both Hebrew rows keep their native RTL direction inside their blocks.
    for (index, text) in authored.prefix(4).enumerated() {
        if pages && index >= 2 { break }
        let row = columns ? index % 2 : index
        let x: CGFloat = columns ? (index < 2 ? 28 : 237) : 112
        draw(text, at: (pages ? 215 : 397) - CGFloat(row) * 40, x: x, hebrew: index == 1 || index == 2)
    }
    if !pages { draw(authored[4], at: 173, x: columns ? 237 : 112) }
    context.endPDFPage()

    for (index, marker) in markers.enumerated() {
        context.beginPDFPage(nil)
        context.addDestination(marker.name as CFString, at: .zero)
        if pages && index == 0 {
            draw(authored[2], at: 245, hebrew: true)
            draw(authored[3], at: 205)
            draw(authored[4], at: 80)
        } else {
            draw("Calibration destination \(index + 2)", at: pageBox.height - 87)
        }
        context.endPDFPage()
    }
    context.closePDF()
}

@MainActor
func nativeText(in data: Data) throws -> String? {
    guard let document = PDFDocument(data: data),
          let first = document.page(at: 0), document.pageCount == 3, first.bounds(for: .mediaBox) == pageBox else {
        throw FixtureError.invalidDocument
    }
    for (index, marker) in markers.enumerated() {
        guard first.annotations.contains(where: { annotation in
            let destination = (annotation.action as? PDFActionGoTo)?.destination ?? annotation.destination
            guard let page = destination?.page else { return false }
            return annotation.type == "Link" && annotation.bounds == marker.bounds
                && document.index(for: page) == index + 1
        }) else { throw FixtureError.invalidLink(index + 2) }
    }

    // Verify the serialized source through the same range lookup as the UI
    // test. The expected string comes from the authored rows.
    guard let text = first.string else { return nil }
    let source = text as NSString
    let start = source.range(of: authored[0])
    guard let last = document.page(at: pages ? 1 : 0), let tail = last.string else { return nil }
    let end = (tail as NSString).range(of: authored[3])
    let note = (tail as NSString).range(of: authored[4])
    guard start.location != NSNotFound, end.location != NSNotFound, note.location != NSNotFound,
          (pages || start.location < end.location), NSMaxRange(end) <= note.location,
          NSMaxRange(note) <= last.numberOfCharacters else { return nil }
    return document.selection(from: first, atCharacterIndex: start.location,
                              to: last, atCharacterIndex: NSMaxRange(end) - 1)?.string
}

@MainActor
func generate(at path: URL, scratch: URL) throws {
    try render(at: scratch)
    let data = try Data(contentsOf: scratch)
    let extracted = try nativeText(in: data)
    guard let extracted, extracted.utf16.elementsEqual(expected.utf16) else {
        throw FixtureError.incorrectText(extracted)
    }
    try data.write(to: path, options: .atomic)
    print("PDFKit verified the exact source UTF-16, three pages, and both calibration links")
    print("Wrote \(path.path)")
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
    layout = parser.add_mutually_exclusive_group()
    layout.add_argument("--pages", action="store_true", help="Split the Hebrew passage over two pages")
    layout.add_argument("--columns", action="store_true", help="Render two separate text columns")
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
            "columns" if options.columns else "pages" if options.pages else "single",
        ])
        return result.returncode


if __name__ == "__main__":
    raise SystemExit(main())
