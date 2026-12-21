import Foundation

/// The app this package is embedded in. Strings that talk about the app the
/// reader is using take their name from here, so renaming the host needs no
/// string edits. "Nook" stays only where it means the real service, or the
/// reading interface of that name.
public enum NookHostApp {
    /// The host's localized display name. Fixed for the life of the process,
    /// because a language change only takes effect at launch.
    public static let displayName = resolveDisplayName(
        localized: Bundle.main.localizedInfoDictionary,
        base: Bundle.main.infoDictionary)

    static func resolveDisplayName(localized: [String: Any]?, base: [String: Any]?) -> String {
        let candidates = [
            localized?["CFBundleDisplayName"], base?["CFBundleDisplayName"],
            localized?["CFBundleName"], base?["CFBundleName"]
        ]
        return candidates.lazy.compactMap { $0 as? String }.first { !$0.isEmpty }
            ?? ProcessInfo.processInfo.processName
    }
}
