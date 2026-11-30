import Foundation

enum ReadrSpeechRate {
    static let steps: [Float] = [0, 0.25, 0.5, 0.625, 0.75, 0.875, 1]

    static func multiplier(for rate: Float) -> Double {
        let rate = Double(rate.isFinite ? min(max(rate, 0), 1) : 0.5)
        return rate <= 0.5 ? 0.5 + rate : 2 * rate
    }

    static func rate(forMultiplier multiplier: Double) -> Float {
        guard multiplier.isFinite else { return 0.5 }
        let value = multiplier <= 1 ? multiplier - 0.5 : multiplier / 2
        return Float(min(max(value, 0), 1))
    }

    static func label(for rate: Float) -> String {
        var value = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), multiplier(for: rate))
        while value.last == "0" { value.removeLast() }
        if value.last == "." { value.removeLast() }
        return value + "x"
    }
}
