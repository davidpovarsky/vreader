# Original PDF selection and annotation native component

## Result and source

On 2026-12-14, the existing PDF selection and per-page annotation tests passed on the new Mac1 M4 host, using the iPhone 17 Pro iOS 27.2 simulator (24B8117), Xcode 27.0 (27A266a), Swift 6.4, Debug/-Onone and strict Swift 6 concurrency.

- Product source: `969f63d3318a403e8b36ebd8cf27c4873af6ec01`.
- Build-for-testing: `job_108edcfd1eee`, 19:10:57–19:11:05 UTC, exit 0.
- Native execution: `job_e4e3529fa5c6`, 19:11:56–19:12:28 UTC, **13 passed, 0 failed, 0 skipped**, with an empty runtimeWarnings array.
- All original source and test hashes matched before and after execution. No product code or test assertions changed.
- The fixture contains 25 complete original production files, the exact complete original AIDocumentSessionID value declaration, the two complete test suites, and their complete glyph-bearing PDF fixture.

The 10 ReadrPDFSelectionSnapshot tests cover per-page text/geometry, native selection copying, a single Hebrew page, later mutation isolation, annotation placement on only selected pages, foreign/empty document rejection, one-use selection tokens and document ownership, menu dispatch ownership, release of the cached native selection, an unrepresentable text-bearing page, and English/Hebrew page ordering across an empty page. The three ReadrPDFHighlightWriter tests cover canonical locators, the unsaved suffix after a partial callback failure, note retention, and rejection of out-of-document anchors.

Both existing edge tests completed their explicit setup requirements. PDFKit actually exposed text and unusable second-page geometry in the zero-horizontal-scale PDF; the snapshot preserved native text while refusing a partial annotation packet. This result does not depend on a skipped or weakened platform setup assertion.

## Exact component boundary

The app host is a minimal UIKit scene used to run the unchanged production component and unchanged tests. It is not the VReader application shell.

The session-ID extraction is byte-exact source bytes 0..<348 from `vreader/Features/AIAgent/Document/AIDocumentProviderRegistry.swift`, source SHA256 `c91eecd9447005bdd850f27a0d4860ffdb2fb13f66bbe33357a0e3660ebf204f`. Both fields and Hashable/Sendable/Codable are present; the original declaration has no conditional guard or explicit initializer. The full source is retained beside the extraction for review. The provider registry and AskAI feature are not compiled or activated by this component.

The writer tests use the existing create callback boundary. They do not prove database durability or atomic transactions. Text equality in these existing tests is Swift String equality; it is not an independent UTF-16 byte-for-byte clipboard assertion.

Still open: full-app compilation/MLX plugin trust gate, real user selection gestures, RTL multi-column dragging, clipboard action routing, actual persistent annotation storage, exact user-supplied PDF acceptance, and broad UI/release gates. No AskAI or WI2 HOLD proposal was applied. The original all-or-unavailable annotation behavior was already present in the source; this work supplies new native component evidence, not a duplicate product fix.

## Evidence and reproducibility

`fixture/manifest.json` pins every original input, exact destination, hash and byte count. `fixture/project.yml`, the UIKit host, the exact extracted value declaration and the original runner with validation bypass flags removed are retained. To reconstruct the fixture, obtain the pinned source commit, copy the original manifest inputs to their listed destinations, and use the recorded prefix for AIDocumentSessionID. The full original declaration source is retained for comparison.

The finite build and native controllers use the existing mac-storage manager, dedicated source/derived workspace, the owned simulator and the original run-tests-owned cleanup runner. No package plugin trust record or validation bypass flag was introduced. Raw build/native/wrapper logs, xcresult summary, source-transfer receipts, resource measurements, controller inputs and physical closure are included. Complete xcresult bundles remain at the exact Mac paths recorded in the delivery manifest.

The first transfer extracted an extra directory envelope because the tar already included fixture/. This was corrected by renaming the owned envelope and moving the complete inner directory; every file hash was checked and no compiler ran during that failed transfer. The failure and correction are retained in tool-receipts.json.

The original wrapper left one sleep 150 watchdog descendant after its native result. The first closure check correctly refused to declare the process group absent. A subsequent exact PID/group/birth/command check identified PID 7676 in the owned group 7657; only that owned sleep was terminated. Physical closure at 19:14:35 UTC confirmed the controller, wrapper, watchdog and group absent and the owned simulator Shutdown. Remaining allocation is zero. The observation and cleanup receipts are retained.

Verified delivery packet: 32,230 bytes, SHA256 `46b4bb7e15c8ef2a20813a21f2dfce5a0e62bc53e63d7bd252894809d6396e25`; all 22 manifest files were rehashed on GCP before intake. Raw .log evidence is explicitly staged despite the repository's global log ignore rule.

Asana scope: UI-SEL-01 `1221012056687090`. The task remains open for the wider acceptance gates.
