# Contract: backup archive format

**level: versioned** (a backup written by one platform must restore on the
other — the materializing-restore interop, feature #46).

Reference: `vreader/Services/Backup/BackupSectionDTOs.swift`.

## Global schema version

`kBackupCurrentSchemaVersion = 3`. Every section JSON is a
`BackupVersionedEnvelope` carrying its own `schemaVersion: Int` so a
restorer can branch per-section without special-casing the whole archive.

## Sections (each a versioned envelope)

| Section file | Envelope | Identity-bearing fields |
|---|---|---|
| annotations | `BackupAnnotationsEnvelope` | book `fingerprintKey`, plain `locatorJSON`, optional highlight `anchor` |
| positions | `BackupPositionsEnvelope` → `positions: [BackupPosition]` | each `BackupPosition` = `{ bookFingerprintKey, locatorJSON, updatedAt, lastOpenedAt?, vreaderLocator? }`, where **`locatorJSON` is JSON for a plain `Locator`** (NOT `VReaderLocator`) — restore decodes `Locator.self`. |
| settings | `BackupSettingsEnvelope` | device-local prefs (not identity) |
| collections | `BackupCollectionsEnvelope` | collection membership by `fingerprintKey` |
| book-sources | `BackupBookSourcesEnvelope` | OPDS/source config |
| per-book-settings | `BackupPerBookSettingsEnvelope` | per-book config keyed by `fingerprintKey` (incl. bilingual config) |
| replacement-rules | `BackupReplacementRulesEnvelope` | content-replacement rules |
| **`reading-history.json`** | `BackupReadingHistoryEnvelope` (**schema-v2 addition**, feature #58) | `ReadingSession` + `ReadingStats` rows keyed by `fingerprintKey` |
| **`ai-conversations.json`** | `BackupAIConversationsEnvelope` / `BackupChatSession` (**schema-v3 addition**, feature #89) | AI chat sessions (book-scoped where applicable) |
| **`library-manifest.json`** | `BackupLibraryManifestEnvelope` (**schema 1**, separate from the global 3) | the library index — book `fingerprintKey` → blob path; the materializing-restore map |

The required fields of the original sections are unchanged across v1/v2/v3.
Readers accept all three versions. The optional objects below are omitted
when absent. Older iOS readers and Android's `BackupJson` ignore unknown
keys and continue to use the required plain `locatorJSON` string.

- `highlights[].anchor` carries the Codable `AnnotationAnchor` object. Its
  single key identifies the case, with the associated values under that key.
  `pdf` carries `page` and `rects` (each `[[x,y],[width,height]]`), `epub`
  carries `href`, `cfi` and `serializedRange` (start/end container paths and
  offsets), and `text` carries `sourceUnitId`, `startUTF16` and `endUTF16`.
  iOS prioritizes UUID and exact profile and anchor hash matches. With an
  anchor missing on either side, fallback requires exactly one local row
  with the same profile and selected text, leaving exact matches reserved.
  Invalid anchors count as missing and never clear a valid local anchor.
- `positions[].vreaderLocator` carries the [VReaderLocator object](locator.md#vreaderlocator-the-persisted-envelope).
  A supported envelope for the same book restores alongside the plain locator.
  Missing, unreadable and foreign envelopes fall back to the plain locator,
  as do conflicting embedded locators or Readium position fields.
  iOS applies the archived position regardless of age. Its archived
  `updatedAt` comes from the book's last-opened or added date.

## Identity rules

- Every cross-book reference is by **`fingerprintKey`** (the canonical
  book identity). A backup written on iOS references books by the same
  fingerprint Kotlin computes — which is exactly why the `fingerprint.md`
  + `locator.md` contracts gate this whole contract. (Backup identity does
  NOT depend on converter determinism: for converted-Kindle formats the
  canonical key is the SOURCE bytes, per `fingerprint.md` / `DECISION.md`.)
- The required `locatorJSON` in both annotations and positions always encodes
  a plain `Locator`. It supplies the portable fallback described in
  [locator.md](locator.md) independently of either optional object.
- `library-manifest.json` (schema 1) is the materializing-restore index:
  `fingerprintKey → blob path`. The canonical `fingerprintKey` is the
  **SOURCE-bytes** key for converted-Kindle formats (`.azw3`/`.mobi`/`.prc`) —
  see `fingerprint.md` + `DECISION.md`. On restore, identity is confirmed by
  re-fingerprinting the **source bytes** (not the converted EPUB), so a Kindle
  book backed up on one platform restores under the same identity on the other
  without requiring byte-identical conversion.

## Cross-platform requirement

- Both platforms read/write schema **3** sections + manifest schema **1**,
  branching on `schemaVersion` for older archives.
- Section DTO field names + JSON shapes must match (canonical JSON, stable
  key order).
- Per the contract merge gate: a backup-schema bump is a **breaking**
  level event (both platforms green) unless purely additive (a new
  optional field / new section).

## Golden vectors / conformance

`contracts/vectors/backup-sections.json` (landed — Android feature #113 WI-3):
one representative canonical section JSON per section + the manifest + metadata.
Both platforms' conformance suites **decode each section into their DTO and
re-encode to a payload whose PARSED JSON equals the vector** (semantic equality —
key order / whitespace / JSON-number formatting insignificant; the contract needs
both platforms to agree on field names + types + values, not byte-identical
output):

- **Swift**: `vreaderTests/Contracts/BackupConformanceTests.swift` (the iOS DTOs).
- **Kotlin**: `android/identity/.../contracts/backup/BackupConformanceTest.kt`
  (the shared `:identity` DTOs the Android app consumes).

Both green against this one vector set ⇒ a backup written by one platform restores
on the other. Identity-bearing detail proven: ISO8601-UTC dates (`.iso8601` /
`IsoInstantSerializer`), base64 `Data` (`Base64DataSerializer`), omitted nil
optionals (Swift `Codable` / Kotlin `explicitNulls=false`), the type-tagged
`BackupDefaultsValue` `{type,value}` union, and **valid-UUID id fields** (iOS uses
strict `UUID`; Kotlin uses `String` — the vectors use real UUIDs so both decode).
A round-trip backup → restore against a live WebDAV is the Phase-2+ end-to-end
acceptance (a separate future backend feature).
