import Foundation

struct TokenSnapshot: Equatable {
    let key: [UInt8]
    let start: Int
    let end: Int
}
var checksum = 0
func previous(_ text: String) -> [TokenSnapshot] {
    PriorSearchTokenizer.tokenize(text).map {
        TokenSnapshot(key: Array($0.normalized.utf8), start: $0.startUTF16, end: $0.endUTF16)
    }
}
func current(_ text: String) -> [TokenSnapshot] {
    SearchTokenizer.tokenize(text).map {
        TokenSnapshot(key: Array($0.normalized.utf8), start: $0.startUTF16, end: $0.endUTF16)
    }
}
@inline(never) func consume(_ tokens: [TokenSnapshot]) {
    for token in tokens {
        checksum &+= token.start &+ token.end &+ token.key.count
    }
}
func measure(_ source: String, _ tokenize: (String) -> [TokenSnapshot]) -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    for _ in 0..<3 { consume(tokenize(source)) }
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000 / 3
}
func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
let text = String(repeating: "Alpha BETA אבג שָׁלוֹם 01234 ", count: 1_000)
let workloads = [
    ("unsupported_first", "😀" + text),
    ("unsupported_last", text + "😀"),
    ("compatibility_last", text + "½™ㄱㅏ"),
    ("multilingual", String(repeating: "Alpha שָׁלוֹם ½™書 ﬁancée café ㄱㅏ 😀\n", count: 600))
]
var results: [[String: Any]] = []
for (name, source) in workloads {
    guard previous(source) == current(source) else {
        fatalError("Fallback source key/range mismatch: \(name)")
    }
    consume(previous(source)); consume(current(source))
    var old: [Double] = [], new: [Double] = []
    for sample in 0..<7 {
        if sample.isMultiple(of: 2) {
            old.append(measure(source, previous)); new.append(measure(source, current))
        } else {
            new.append(measure(source, current)); old.append(measure(source, previous))
        }
    }
    results.append(["name": name, "utf16": source.utf16.count,
        "prior_64cc_ms": old, "candidate_ms": new,
        "prior_64cc_median_ms": median(old), "candidate_median_ms": median(new),
        "ratio": median(new) / median(old), "exact_tokens_and_ranges": true])
}
let data = try JSONSerialization.data(withJSONObject:
    ["workloads": results, "checksum": checksum], options: [.sortedKeys])
print(String(decoding: data, as: UTF8.self))
