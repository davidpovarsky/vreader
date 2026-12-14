# Native EPUB anchor regression — 2026-12-14

The existing continuous-scroll generator passes the new real iOS WebKit regression component. No production reading-engine code changed in this work. The PR adds five Swift Testing definitions with fourteen parameterized WebKit cases, registers the file in the original app test target, and preserves the paired native evidence.

## Actual paired result

Both runs use the identical test fixture `394f530cf2686675943c1c1e9d35fa913f0c0bf6bba78de11dcef129f3ea5cdb`, the same ten complete production-source files, and the same original Anchor/Observer tests. Only the complete generator file differs between the two variants.

| Component | Preimage control | Current production |
| --- | ---: | ---: |
| Test definitions | 10 passed / 8 failed | 18 passed / 0 failed |
| Parameterized invocations | 13 passed / 16 failed | 29 passed / 0 failed |
| Native WebKit invocations reaching measurements | 14 / 14 | 14 / 14 |
| Skipped tests | 0 | 0 |
| Setup failures | 0 | 0 |
| Runtime warnings in xcresult summary | 0 | 0 |

| Native operation | Cases | Preimage movement | Current movement |
| --- | ---: | --- | --- |
| Prepend previous chapter | 4 | 1,190–1,200 CSS px | 0 CSS px |
| Evict chapter above viewport | 4 | 160 CSS px | 0 CSS px |
| Evict chapter below viewport | 2 | 0 CSS px | 0 CSS px |
| Decode a real PNG above the viewport | 2 | 384 CSS px | 0 CSS px |
| Prepend into empty root | 2 | scrollTop 1,075; first line offscreen | scrollTop 0; first glyph top 1.5 |

The four-case groups cover LTR/RTL and both 275/1,375 px trailing chapters. Image cases decode an actual 32×384 PNG and require a measured 384 px height increase across the old viewport top. Coordinate measurements use a real DOM Range over rendered glyphs in an attached, nonpersistent WKWebView. Text comparisons use UTF-16 elements. No network content, user book, artificial DOM geometry, or replacement scrolling algorithm is used.

The original JavaScriptCore suites remain separate: seven Anchor definitions/nine invocations and six Observer definitions. The five added WebKit definitions/fourteen invocations bring the total to eighteen definitions/twenty-nine invocations.

## Source and execution boundary

- Current source commit: `a99bb4e37222a9e71bc0fd6bb375daa74789efdd`.
- Preimage generator: original whole file from `2b52ec5331e1b254fcf50c59494514d8889bb439`, SHA-256 `e05a765d4efa8391e293efdfa6698f31dc004b47b581352b1cd42c95cfa7d431`.
- Current generator: SHA-256 `a4844113a0bd54f130960fed1488437302075349de147eb0d323974341ed6f34`, already integrated before this PR.
- Each fixture manifest pins ten complete product files and three test files. The original Coordinator, Bridge, SpineWindow, ProgressCalculator and WebViewEvaluatorHandle files supply the existing bridge-parser dependency; the coordinator's live navigation/gesture path is not exercised.
- Machine: new M4, macOS 27.2.1, Xcode 27.0, iOS Simulator 27.2 build 24B8117, arm64. Configuration: Debug, enable-testing, -Onone.
- The component has no MLX/CudaBuild dependency. No plugin trust record or validation-bypass flag was added. Full-app validation remains a separate open gate.

The original application project receives only four test-registration additions. Its inverse is byte-identical to the previous project. `plutil` accepts the complete candidate project; the new file reference occurs once in the original Reader group and its build-file reference occurs once in the original `vreaderTests` source phase. This structural check is not a full-app build.

## Preserved preparation and diagnostic attempts

1. Preimage BFT01 failed before tests because the new NSObject fixture initializer incorrectly threw. A private initializer plus throwing factory preserved all setup checks and test bodies.
2. BFT02 refused admission before starting a compiler. It is neither a product failure nor a test result.
3. BFT03 exposed the omitted original `EPUBScrollBoundarySignal.parse` dependency. Five whole existing product files were added to both isolated targets; no parser substitute or extracted behavior was introduced.
4. BFT04 passed. The first native preimage run used fixture `f9008f62…` and produced the same 10/18 and 13/29 result. All its evidence remains present.
5. That first run also measured a 25 px glyph in the fixture's 20 px line box. Before running current production, the sole fixture change increased line-height from 20 to 28 px. The inverse reconstructs `f9008f62…` exactly; every assertion, tolerance, case matrix and generator call remains unchanged. Both variants were rebuilt and run with the revised `394f530c…` fixture.
6. Preimage BFT05 and current BFT01 passed. Native preimage02 finished at 20:17:38 UTC; current native01 finished at 20:22:25 UTC with all tests passing.

## Evidence and physical closure

`evidence/paired-native-comparison.json` binds all fourteen old/new measurements. Original build/native logs, summaries, controller receipts, earlier fixture versions, manifests and source-bound admission records are retained. The delivery manifest enumerates 131 payload files; its own digest is recorded by the outer transfer receipt rather than a self-referential entry.

Current native job: `job_cf88260d4d9a`. Independent closure at 20:23:50.896 UTC has SHA-256 `1ccd7e2d50d63e9e00fa770fdac7aa1690a22d0b5a066395de9479cd7681e19a`: controller, wrapper and exact owned watchdog identities/process group absent in two observations; owned simulator Shutdown; all thirteen source/test pins unchanged; remaining RAM/NEW allocation zero. Only exact owned orphan watchdogs were terminated. No foreign process, simulator, cache or source was changed.

The native packet is 256,380 bytes, SHA-256 `66989a6fc227229cb4e0d3c75a67ac19f15e83a5326feea318a03b42a54f684d`. GCP intake reverified all 131 payloads. Full xcresult bundles remain at the original retained Mac evidence paths recorded in the receipts.

## Remaining acceptance

This closes the short native generator/observer component gap on the stated sources. It does not close the historical 2 h/8 h/24 h campaign, real drag/momentum behavior, coordinator integration, multiwindow stress, full-app sanitizers, clipboard delivery, database durability, PDF ownership failures in the full app, physical-device behavior, or release acceptance. QL-09 is the adopted Readr UI domain inside VReader; these transactions must not be counted again as a separate Readr application run. MASTER and the broader QL-09/QL-10 tasks remain open.
