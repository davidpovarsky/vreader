import Foundation
import PDFKit

// Replaces every letter by a fixed letter of the same kind, so the book's text is not in the output.
// UTF-16 lengths, spaces and line breaks stay, so offsets still match PDFPage.string.
func kind(_ c: Character) -> String {
    guard let s = c.unicodeScalars.first else { return "unknown" }
    if c.isNewline { return "newline" }
    if c.isWhitespace { return "space" }
    switch s.value {
    case 0x0591...0x05BD, 0x05BF, 0x05C1, 0x05C2, 0x05C4, 0x05C5, 0x05C7: return "hebrew-mark"
    case 0x05D0...0x05F2, 0xFB1D...0xFB4F: return "hebrew"
    default: break
    }
    if c.isNumber { return "digit" }
    if s.properties.isAlphabetic, s.value < 0x0250 { return "latin" }
    if c.isPunctuation || c.isSymbol { return "punctuation" }
    return "unknown"
}
func masked(_ text: String) -> String {
    text.map { c -> String in
        let k = kind(c), n = String(c).utf16.count
        if k == "space" || k == "newline" { return String(c) }
        let base = ["hebrew": "\u{05D0}", "hebrew-mark": "\u{05B0}", "latin": "a", "digit": "0",
                    "punctuation": "."][k] ?? "\u{FFFD}"
        return base + String(repeating: "\u{05B0}", count: n - 1)
    }.joined()
}

// swift dump-glyphs.swift <file.pdf> <page number, from 1> <new output file.json> [--with-text]
// Reads the PDF only and writes one new file. Without --with-text the output holds no text of the book.
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1)
}
func box(_ rect: CGRect?) -> [Double]? {
    guard let rect, !rect.isNull, !rect.isInfinite else { return nil }
    let v = [rect.origin.x, rect.origin.y, rect.width, rect.height].map { Double($0) }
    return v.allSatisfy(\.isFinite) ? v : nil
}
struct Glyph: Encodable {
    let index: Int                 // UTF-16 offset in PDFPage.string
    let length: Int
    let kind: String
    let selection: String?         // what PDFKit selects for this range
    let selectionMatches: Bool     // the selection returns exactly this character
    let selectionBounds: [Double]? // x, y, width, height in page space
    let characterBounds: [[Double]?]
}
struct Dump: Encodable {
    let page: Int, masked: Bool, rotation: Int, mediaBox: [Double]?, cropBox: [Double]?
    let stringLength: Int, numberOfCharacters: Int
    let string: String?
    let characters: [Glyph]
}

let args = CommandLine.arguments
guard args.count == 4 || (args.count == 5 && args[4] == "--with-text"), let number = Int(args[2]) else {
    fail("usage: swift dump-glyphs.swift file.pdf page output.json [--with-text]")
}
let plain = args.count == 5
let output = URL(fileURLWithPath: args[3])
guard !FileManager.default.fileExists(atPath: output.path) else { fail("The output file already exists") }
guard let document = PDFDocument(url: URL(fileURLWithPath: args[1])) else { fail("Cannot open the PDF") }
guard !document.isLocked, document.allowsCopying else { fail("The PDF is locked or does not allow copying") }
guard (1...max(1, document.pageCount)).contains(number), let page = document.page(at: number - 1) else {
    fail("The PDF has \(document.pageCount) pages")
}
let show: (String) -> String = plain ? { $0 } : masked
let source = page.string ?? "", count = page.numberOfCharacters
var glyphs: [Glyph] = [], offset = 0
for c in source {
    let range = NSRange(location: offset, length: String(c).utf16.count)
    let selection = NSMaxRange(range) <= count ? page.selection(for: range) : nil
    glyphs.append(Glyph(index: offset, length: range.length, kind: kind(c),
        selection: selection?.string.map(show), selectionMatches: selection?.string == String(c),
        selectionBounds: box(selection?.bounds(for: page)),
        characterBounds: (offset..<NSMaxRange(range)).map { $0 < count ? box(page.characterBounds(at: $0)) : nil }))
    offset = NSMaxRange(range)
}
let dump = Dump(page: number, masked: !plain, rotation: page.rotation, mediaBox: box(page.bounds(for: .mediaBox)),
    cropBox: box(page.bounds(for: .cropBox)), stringLength: offset, numberOfCharacters: count,
    string: page.string.map(show), characters: glyphs)
do { try JSONEncoder().encode(dump).write(to: output, options: .withoutOverwriting) }
catch { fail("Cannot write the output file") }
print("page \(number): \(glyphs.count) characters, \(glyphs.filter { !$0.selectionMatches }.count) not matched")
