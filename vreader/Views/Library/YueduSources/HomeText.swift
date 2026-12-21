// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
import Foundation

/// The home's text, in place of upstream's `localized(_:)`: a catalog of its own, `YueduHome`,
/// English in the source and Hebrew beside it.
func homeText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "YueduHome")
}
