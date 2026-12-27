#!/usr/bin/env swift
// macOS: swift scripts/make-asufot-hebrew-pdf.swift output.pdf words
// "visual" reverses drawing order while keeping the same word positions.
import AppKit
import CoreText

enum FixtureError: Error { case invalidArguments, missingArial, invalidOutput }

@MainActor
func generate(at path: URL, mode: String) throws {
    var box = CGRect(x: 0, y: 0, width: 480, height: 680)
    guard let context = CGContext(path as CFURL, mediaBox: &box, nil) else {
        throw FixtureError.invalidOutput
    }
    guard let font = NSFont(name: "ArialMT", size: 12),
          let small = NSFont(name: "ArialMT", size: 9) else { throw FixtureError.missingArial }
    let style = NSMutableParagraphStyle()
    style.baseWritingDirection = .rightToLeft
    let right = [
        "ולעמול ולתקן כמה ימים בכמה פעמים, אלא",
        "הששי כולל הכל ומתקן הכל והבן. עוד טעם",
        "נוסף, היות הששי רומז ליסוד, וזה עיקר וכל",
        "ענין הגלות והגאולה תלוי בו, כי הוא נקרא",
        "גואל (זוה״ק ח״ב קטו:) והיות הלימוד דוקא",
        "בלילה, הוא מטעם שהשכינה שולטת בלילה",
        "משקה של הפרי עצמו. ע״ש. ואין דבריו",
        "מוכרחים, והעיקר כמו שהבאנו מהא״ר"
    ]
    let left = [
        "בלילה, דבר כפי עניינו. וכן אמרו רבותינו",
        "בפרקי דרבי אליעזר (פרק מו) וכו׳. עכ״ל.",
        "ומקור דברי רבינו האר״י ז״ל הוא בשער",
        "המצות (פר׳ ואתחנן דל״ה ע״ב) וז״ל: ובליל",
        "ששי תקרא כ״ו פסוקים מן הפרשה עצמה,",
        "אותם שאחרי כ״ו פסוקים ראשונים. אבל",
        "והרא״ש סוברים כן. ע״ש. ומיהו יש לעשות",
        "כמו שכתב מרן, שמערבו מעט מעט, שלא"
    ]

    func column(_ lines: [String], left: CGFloat, right: CGFloat) {
        for (row, text) in lines.enumerated() {
            let y = 600 - CGFloat(row) * 16
            var inParentheses = false
            let runs = text.split(separator: " ").map { word -> (CTLine, CGFloat) in
                if word.hasPrefix("(") { inParentheses = true }
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: inParentheses ? small : font, .paragraphStyle: style
                ]
                if word.contains(")") { inParentheses = false }
                let attributed = NSAttributedString(string: String(word), attributes: attributes)
                let line = CTLineCreateWithAttributedString(attributed as CFAttributedString)
                return (line, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)))
            }
            let gap = (right - left - runs.reduce(0) { $0 + $1.1 }) / CGFloat(runs.count - 1)
            var x = right
            var placed: [(CTLine, CGFloat)] = []
            for (line, width) in runs {
                x -= width
                placed.append((line, x))
                x -= gap
            }
            if mode == "visual" { placed.reverse() }
            for (line, origin) in placed {
                context.textMatrix = .identity
                context.textPosition = CGPoint(x: origin, y: y)
                CTLineDraw(line, context)
            }
        }
    }

    context.beginPDFPage(nil)
    column(right, left: 250, right: 428)
    column(left, left: 50, right: 228)
    context.endPDFPage()
    context.closePDF()
}

let arguments = CommandLine.arguments
guard arguments.count == 3, ["words", "visual"].contains(arguments[2]) else {
    throw FixtureError.invalidArguments
}
try generate(at: URL(fileURLWithPath: arguments[1]), mode: arguments[2])
