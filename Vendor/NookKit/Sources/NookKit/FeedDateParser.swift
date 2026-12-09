import Foundation

enum FeedDateParser {
    static func date(from value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        for formatter in isoFormatters {
            if let date = formatter.date(from: trimmed) { return date }
        }

        return patternFormatters.lazy
            .compactMap { $0.date(from: trimmed) }
            .first
    }

    /// ISO 8601 option sets: full internet date-time, then the same with
    /// fractional seconds. (Date-only is handled by the strict `yyyy-MM-dd`
    /// pattern below; `ISO8601DateFormatter`'s `.withFullDate` is too lenient —
    /// it also matches date-time strings and drops their time.)
    private static let isoOptionSets: [ISO8601DateFormatter.Options] = [
        [.withInternetDateTime],
        [.withInternetDateTime, .withFractionalSeconds],
    ]

    /// Built once, like `patternFormatters` below, and never mutated afterwards —
    /// which is what makes a shared formatter safe to parse with from any thread.
    ///
    /// They used to be allocated per call, two of them, which is fine at feed-parse
    /// rates and was not fine once a comment's timestamp went through here: the
    /// reader resolves one per comment body, so a thirty-comment thread paid sixty
    /// formatter allocations every time the section was re-evaluated.
    // `nonisolated(unsafe)` rather than a lock: these are configured here and never
    // written again, and Apple's formatters are documented safe to *parse* with
    // concurrently — it is mutation that is not. `patternFormatters` below has had
    // the same shape all along and only escapes the annotation because `DateFormatter`
    // is marked `Sendable` in the SDK and `ISO8601DateFormatter` is not.
    nonisolated(unsafe) private static let isoFormatters: [ISO8601DateFormatter] = isoOptionSets.map { options in
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = options
        return formatter
    }

    /// `DateFormatter` fallbacks for shapes `ISO8601DateFormatter` rejects: RFC
    /// 822 variants, and ISO-like stamps missing seconds or a timezone.
    private static let patternFormatters: [DateFormatter] = [
        // RFC 822 (RSS pubDate)
        "EEE, d MMM yyyy HH:mm:ss Z",
        "EEE, dd MMM yyyy HH:mm:ss Z",
        "EEE, d MMM yyyy HH:mm:ss zzz",
        "EEE, dd MMM yyyy HH:mm:ss zzz",
        "EEE, d MMM yyyy HH:mm Z",
        "EEE, dd MMM yyyy HH:mm zzz",
        "d MMM yyyy HH:mm:ss Z",
        "dd MMM yyyy HH:mm:ss Z",
        // ISO-like without a timezone (read as UTC) or without seconds
        "yyyy-MM-dd'T'HH:mm:ssZZZZZ",
        "yyyy-MM-dd'T'HH:mm:ss",
        "yyyy-MM-dd'T'HH:mmZZZZZ",
        "yyyy-MM-dd'T'HH:mm",
        "yyyy-MM-dd HH:mm:ss",
        "yyyy-MM-dd",
    ].map(makeFormatter)

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        // Default zone for patterns that carry none; patterns with Z/ZZZZZ
        // override this from the parsed string.
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = format
        return formatter
    }
}

