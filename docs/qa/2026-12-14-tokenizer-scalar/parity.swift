import Foundation
import Dispatch

struct TokenSnapshot: Equatable {
    let key: [UInt8]
    let start: Int
    let end: Int
}
func current(_ text: String) -> [TokenSnapshot] {
    SearchTokenizer.tokenize(text).map { TokenSnapshot(key: Array($0.normalized.utf8), start: $0.startUTF16, end: $0.endUTF16) }
}
func mapped(_ text: String) -> [TokenSnapshot] {
    MappedSearchTokenizer.tokenize(text).map { TokenSnapshot(key: Array($0.normalized.utf8), start: $0.startUTF16, end: $0.endUTF16) }
}
func prior(_ text: String) -> [TokenSnapshot] {
    PriorSearchTokenizer.tokenize(text).map { TokenSnapshot(key: Array($0.normalized.utf8), start: $0.startUTF16, end: $0.endUTF16) }
}
func snap(_ key: String, _ start: Int, _ end: Int) -> TokenSnapshot {
    TokenSnapshot(key: Array(key.utf8), start: start, end: end)
}
var assertions = 0
var failures: [[String: Any]] = []
func verify(_ condition: Bool, _ label: String, _ text: String) {
    assertions += 1
    if !condition && failures.count < 20 {
        failures.append(["label": label, "scalars": text.unicodeScalars.map { String($0.value, radix: 16) }])
    }
}
let expectations: [(String, [TokenSnapshot])] = [
    ("", []), ("½", [snap("1", 0, 1), snap("2", 0, 1)]),
    ("™", [snap("tm", 0, 1)]),
    ("㍿", [snap("株", 0, 1), snap("式", 0, 1), snap("会", 0, 1), snap("社", 0, 1)]),
    ("שָׁלוֹם־עוֹלָם", [snap("שלום", 0, 7), snap("עולם", 8, 14)]),
    ("😀 שָׁלוֹם", [snap("שלום", 3, 10)]),
    ("𠀀書", [snap("𠀀", 0, 2), snap("書", 2, 3)]),
    ("ㄱㅏ", [snap("가", 0, 2)]),
    ("ᄀ\u{301}ᅡ", [snap("가", 0, 3)]),
    ("\u{05B0}א", [snap("א", 1, 2)]),
    ("\u{05B0}a", [snap("a", 1, 2)]),
    ("\u{05B0}\u{0591}", []),
    ("a\r\n\u{05B0}b", [snap("a", 0, 1), snap("b", 4, 5)]),
    ("a\u{05B0}b", [snap("ab", 0, 3)]),
    ("אב־\u{05B0}גד", [snap("אב", 0, 2), snap("גד", 4, 6)]),
    ("AZ09_אב׳גד״הו־ז", [snap("az09", 0, 4), snap("אב", 5, 7), snap("גד", 8, 10), snap("הו", 11, 13), snap("ז", 14, 15)])
]
for (text, tokens) in expectations {
    verify(current(text) == tokens, "expected", text)
}
var corpus = expectations.map(\.0)
let eligible = Array(0...127) + Array(0x590...0x5ff)
for value in eligible {
    let c = String(UnicodeScalar(value)!)
    for (prefix, suffix) in [
        ("", ""), ("A", "Z"), ("א", "ב"), (" ", " "), ("\r\n", "\n"),
        ("א\u{05B0}", "\u{05C1}ב"), ("\u{05B0}", "A"), ("־", "׳"),
        ("a\u{05B0}", "\u{05C7}"), ("0", "9")
    ] { corpus.append(prefix + c + suffix) }
}
let marks = (0x590...0x5ff).compactMap(UnicodeScalar.init).filter { $0.properties.generalCategory == .nonspacingMark }
for a in marks {
    for b in marks {
        corpus.append("A" + String(a) + String(b) + "ב")
        corpus.append(" " + String(a) + String(b) + "A")
    }
}
var seed: UInt64 = 0x7f1757a35c5a4a8e
func next() -> UInt64 {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return seed
}
for _ in 0..<4096 {
    var text = ""
    for _ in 0..<24 { text.unicodeScalars.append(UnicodeScalar(eligible[Int(next() % UInt64(eligible.count))])!) }
    corpus.append(text)
}
let fallback = ["é", "ß", "İ", "ﬁ", "ℌ", "½", "™", "㍿", "ㄱㅏ", "ᄀ\u{301}ᅡ", "漢", "ｶﾞ", "𠀀", "😀", "👩‍💻", "\u{301}", "\u{200D}", "\u{202E}", "\u{1D165}", "\u{FB2A}", "a\u{20DD}", "\u{FE0F}"]
for c in fallback {
    for (prefix, suffix) in [("", ""), ("A", "ב"), ("א\u{05B0}", "\u{05C1}B"), ("a־", "ג׳"), ("😀 ", " עולם")] {
        corpus.append(prefix + c + suffix)
    }
}
for _ in 0..<1024 {
    var text = ""
    for _ in 0..<12 {
        if next() % 5 == 0 { text.append(fallback[Int(next() % UInt64(fallback.count))]) }
        else { text.unicodeScalars.append(UnicodeScalar(eligible[Int(next() % UInt64(eligible.count))])!) }
    }
    corpus.append(text)
}
for text in corpus {
    let expected = mapped(text)
    verify(current(text) == expected, "mapped-parity", text)
    verify(current(text) == prior(text), "prior-parity", text)
}
@inline(never) func measure(_ runs: Int, _ body: () -> Int) -> (Double, Int) {
    var checksum = 0
    let start = DispatchTime.now().uptimeNanoseconds
    for _ in 0..<runs { checksum &+= body() }
    return (Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000 / Double(runs), checksum)
}
func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
let workloads = [
    ("ascii", String(repeating: "The Quick Brown Fox Jumps Over 13 Lazy Dogs!!! ", count: 2000)),
    ("hebrew", String(repeating: "שָׁלוֹם עוֹלָם תּוֹרָה וּתְפִלָּה 123־אבג\n", count: 1500)),
    ("hebrew_plain", String(repeating: "שלום עולם תורה ותפילה 123־אבג\n", count: 2000))
]
var performance: [[String: Any]] = []
var checksum = 0
for (name, text) in workloads {
    func original() -> Int {
        BaselineSearchTokenizer.tokenize(text).reduce(0) { $0 &+ $1.startUTF16 &+ $1.endUTF16 &+ $1.normalized.utf8.count }
    }
    func candidate() -> Int {
        SearchTokenizer.tokenize(text).reduce(0) { $0 &+ $1.startUTF16 &+ $1.endUTF16 &+ $1.normalized.utf8.count }
    }
    checksum &+= original(); checksum &+= candidate()
    var old: [Double] = []; var new: [Double] = []
    for i in 0..<7 {
        let first = measure(3, i.isMultiple(of: 2) ? original : candidate)
        let second = measure(3, i.isMultiple(of: 2) ? candidate : original)
        if i.isMultiple(of: 2) { old.append(first.0); new.append(second.0) }
        else { new.append(first.0); old.append(second.0) }
        checksum &+= first.1; checksum &+= second.1
    }
    performance.append(["name": name, "utf16": text.utf16.count,
        "baseline_ms": old, "candidate_ms": new,
        "baseline_median_ms": median(old), "candidate_median_ms": median(new),
        "ratio": median(new) / median(old)])
}
let report: [String: Any] = ["expectation_cases": expectations.count, "parity_cases": corpus.count,
    "assertions": assertions, "failures": failures, "performance": performance, "checksum": checksum]
let json = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted])
print(String(decoding: json, as: UTF8.self))
if !failures.isEmpty { exit(1) }
