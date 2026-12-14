# Current-source intake of original Yuedu / Nook work — 2026-12-14

## Source merged for development

The merge is based on current VReader source dda99f5051e49b3f456d68916f935a8ecf3eeb05 and retains the full four-commit original feature history ending at3950fc33fe1468036ba6aab36bcee84a7333a97b:
1. 41431dcccfa6b23a2d8a0bfb16b0766838c7a177 — original Yuedu surfaces / Nook core.
2. 0155bb7529a8ae7ee868a36144aaeb11b1750437 — original full NookReaderUI workspace.
3. 51732e33ee852d09691c3dbcc6c6959a02c02992 — restored original Home accessibility identities.
4. 3950fc33fe1468036ba6aab36bcee84a7333a97b — ReaderPresentationSession ownership core and36 tests.

The tested candidate source tree before adding this evidence is55b95eba7a1026ec0ab5f02ae791f476780ca90d. All154 original Vendor/NookKit files match their source pins. The only textual merge conflict was architecture documentation; both complete appended sections were retained. Source adapters and the generated project delta were reviewed before integration.

VReader remains the host and existing PDFKit/Readium/Foliate/TextKit, locators, persistence and original Readr book/PDF reader files remain unchanged by this intake. Existing modified consumer files are the library/home/sidebar/article routing, cover color-reporting adapter and original BookImporter integration. Yuedu MPL-2.0 and Nook MIT upstream notices and pinned provenance are preserved.

## Project and dependency verification

Apple plutil parsed both current and merged PBX files. Semantic comparison preserved every existing target source/resource/framework member, target settings and product type. App adds28 sources,1 localization and NookKit/NookReaderUI; unit target adds3 test files and NookKit;112 UI-test source entries remain unchanged. Generated object ID churn was checked by semantic paths and compiler flags, not accepted by text alone.

All25 existing package pins remain unchanged. The two added immutable pins are swift-markdown0.8.0 at3c6f9523da3a1ec2fd829673e472d95b8097a3b8 and swift-cmark0.8.0 at924936d0427cb25a61169739a7660230bffa6ea6. The independent component uses exactly those two pins and the unchanged local NookKit manifest. Its resolved states were checked after the build.

## Fresh native evidence

New Mac1 M4, macOS27.2.1, Xcode27.0, iOS27.0 Simulator SDK:
- Entire original NookKit and NookReaderUI modules compiled and linked into an isolated real UIKit host: job_e7405a880edb,262.405s, exit0, finished18:13:48UTC. All source hashes and both package states unchanged; no plugin trust/bypass or signing.
- Exact original36 ReaderPresentationSession tests executed against the full real NookKit module on iOS27.2/24B8117 arm64 iPhone17Pro: job_e8eddea31108,36/36 PASS,0 failures,0 skips, finished18:17:28UTC.
- The first preparation attempt stopped at an original mac-storage plan read timeout before any compiler; that was not a product compile failure.
- Original exact-PID watchdog retained without validation bypass flags. Simulator shutdown0. Independent closure observed controller88131/wrapper88350/group88350 absent at18:20:17UTC, with remaining phase RAM/NEW0. All source/caches/results retained.

These are full module compilation and ownership-core test results. They are not a full VReader app build or native UI workflow acceptance. The whole app remains blocked at unapproved CudaBuild validation; no previous whole-app PASS is reassigned to this source.

## Authority and remaining work

Current Asana task1221323292619326 and its actual comments were reread. The documented17:00 owner approval1221348360539914 supersedes the16:11 design-pending note. The current V5 owner explicitly authorizes independent safe development integration. No HOLD feature is activated: the separate AskAI INTEGRATION_HOLD proposal is absent and its source/test areas are byte-unchanged; Plus/auth/sync activation is not added.

WI1 is still an ownership foundation, not an implemented WI2 SwiftUI wiring claim. Back/resize/dismiss identity, asynchronous save completion qualification, exact offline/deletion lookup, shared session/window continuity, direct Hanlin/notes/TTS, complete catalog managers and original UI acceptance remain open. Main/release/signing/TestFlight are outside this development merge.

The manifest hashes the native source/test pins, unchanged host test methods, original controllers/watchdog, raw runtime logs and result summaries, compressed full build log, semantic PBX review and physical closure. Native fixture Vendor files are the exact already-versioned source in this repository, not a second copy in these artifacts.

Identity: Omer under Ariel; conv-7f1757a35c5a4a8eb58c62eff20d30ae / agent-26eb42eaf81c44739e2c70ec8cf8e218.
