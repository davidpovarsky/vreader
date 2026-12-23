import Foundation
import NookKit

/// The app's user-visible name and the descriptions built from it.
///
/// `Resources/Brand.xcstrings` is the single source of truth. To rename the app,
/// edit `brand.name` there and run `scripts/sync-brand.py`. Identities (bundle
/// ID, storage paths, defaults keys, type names) deliberately do not follow it.
///
/// App Intents static metadata cannot use these accessors, because it is
/// extracted at compile time: write
/// `LocalizedStringResource("brand.sharedItem", table: "Brand")` there instead.
nonisolated enum AppBrand {
    /// The app name in the user's language.
    static var name: String { String(localized: "brand.name", table: "Brand") }

    /// The app's product token for User-Agent headers, such as "Asufot/1.0".
    /// Defined in NookKit because its feed requests send the same one.
    static var userAgent: String { NookHostApp.userAgent }

    /// The type name of an item shared from the app, such as "Asufot item".
    static var sharedItem: String { String(localized: "brand.sharedItem", table: "Brand") }

    /// The title of the action that receives a shared item.
    static var receiveSharedItem: String { String(localized: "brand.receiveSharedItem", table: "Brand") }

    /// A name for an exported file: the app name plus `pathExtension`.
    static func fileName(pathExtension: String) -> String {
        let base = name.replacing("/", with: "-")
        return pathExtension.isEmpty ? base : base + "." + pathExtension
    }
}
