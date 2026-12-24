// Purpose: SwiftUI Environment injection for the live BookImporter so feature
// #46's WebDAVSyncView can pass it to WebDAVProviderFactory without
// threading the reference through every parent view.
//
// @coordinates-with: VReaderApp.swift, WebDAVSyncView.swift,
//   PersistenceActorEnvironment.swift, BookImporting.swift

import SwiftUI

/// Kept as a plain reference. SwiftUI has to decide whether the value changed; with the protocol value,
/// and with an Equatable holder around it, it found the same importer different in a full test run and
/// redrew every page that reads it with any change of the environment.
private struct BookImporterKey: EnvironmentKey {
    static var defaultValue: AnyObject? { nil }
}

extension EnvironmentValues {
    /// The live BookImporter for this app launch. Nil in previews and tests
    /// that don't inject one — consumers should treat it as optional. When
    /// nil, feature #46's materializing restore falls back to v1-format
    /// behavior (metadata-only, books skipped).
    var bookImporter: (any BookImporting)? {
        get { self[BookImporterKey.self] as? any BookImporting }
        set { self[BookImporterKey.self] = newValue.map { $0 as AnyObject } }
    }
}
