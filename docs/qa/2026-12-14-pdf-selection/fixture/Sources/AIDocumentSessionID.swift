// Purpose: Main-actor live-document registry keyed by reader session identity.
// Generation-bearing registrations prevent stale teardown from unregistering a
// newer mount that reused the same reader token.

import Foundation

struct AIDocumentSessionID: Hashable, Sendable, Codable {
    let fingerprintKey: String
    let readerToken: UUID
}

