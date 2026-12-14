# Original native PDF ownership diagnosis — 2026-12-14

## Actual result and limit

The three original ownership tests passed unchanged against current production code in two isolated native configurations: Release with -Onone and DEBUG. No PDF product change was made or justified by these results. They narrow the previous diagnosis but do not close the historic whole-app1357/1360 result, the three full-app PDFView failures, mounted-reader memory acceptance, or UI gates.

Base production source: dda99f5051e49b3f456d68916f935a8ecf3eeb05. Runtime: real iOS Simulator27.2 build24B8117, iPhone17Pro arm64 on new Mac1 M4/macOS27.2.1; Xcode27.0, SDK27.0.

## Original tests and source boundaries

All three original method bodies, original PDFDocument/PDFPage fixtures, six release assertions and strict2s/5s deadlines were preserved:
- unconnectedLoadedViewReleasesAfterDeferredWork()
- observeMatchedBareAndConnectedViewsAcrossMainRunLoop()
- connectionDoesNotRetainTheReader()

Release component: complete unchanged ReadrPDFViewConnection and ReadrPDFCapabilities files. The unrelated DEBUG witness method is conditionally absent, not replaced.

DEBUG component: the complete original connection, capabilities, native viewport, native state witness, native offset observer and thumbnail strip files, plus the exact complete ReadrPDFPresentationResume declaration. The extraction preserves its original canImport(UIKit) guard/import, all seven fields, Codable/Equatable/Sendable and computed isValid. There is no explicit initializer in the original. The628-byte prefix and original closing #endif are retained; full original SourceResumeStore is included as extraction proof.
- Original source SHA256 d41c4f224abee0a8477871e956205241963240fc9ec8d3bbdaea867c45cd2dea
- Complete guarded declaration SHA2562b779f3e84afa361a2bedbb6924cbd0385a67261bbfd4d98656f757c1527b4d2

No stubs, substitute ports, new ownership implementation or framework behavior replacement were introduced. DEBUG compile flags were observed in the real build log. These tests create the original bare PDFView fixtures; compiling the native viewport/witness does not claim mounted-view interaction coverage.

## Native observations

Release: job_de2183f31efb, finished18:03:28UTC;3/3 PASS,0skip. Bare control released by250ms and connected view/weak handle by500ms in the matched sequence. Individual connection-release test passed in0.268s.

DEBUG: job_c1195af5e2f8, finished18:14:58UTC;3/3 PASS,0skip. Bare control released by1000ms and connected view/weak handle by500ms in the matched sequence. Individual connection-release test passed in0.377s.

These timings are observations from their respective runs, not a deterministic service-level guarantee. Both keep the original hard deadlines. Deferred native retention was visible before release in both cases.

Both owned simulator shutdowns returned0. DEBUG independent closure at18:17:45 confirmed exact controller86014,wrapper86290 and PG86290 absent by zero-signal process queries after a ps read timeout; no termination signal was sent. Later phases are scoped separately.

## Execution corrections preserved

The minimal UIKit fixture first failed to launch because SDK27 requires UIScene. Only fixture host/plist was corrected. A subsequent recovered per-method filter discovered0 tests; that result is explicitly not counted as PASS. The completed runs select the entire isolated target containing exactly the original three methods. No further identical Release rerun was used.

The full current app build stopped at Validate plug-in CudaBuild before app compilation. The pinned mlx-swift revision has no verified approval in this session. No trust record, skipPackagePluginValidation, skipMacroValidation or dependency-graph bypass was added. The full-app gate remains open.

The evidence manifest hashes the actual logs, receipts, fixture sources, original watchdog/controllers and source extraction proof. Full xcresult bundles/source caches remain in the owned Mac roots. No historical failure is rewritten or marked accepted by this component diagnosis.
