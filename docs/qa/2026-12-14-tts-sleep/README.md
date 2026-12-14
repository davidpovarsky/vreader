# Preserve narration sleep time across paused or preparing playback

Base: `13e4f3ced76fa4272c4fbaa0bfa9edb946522a67`.
Recovered original regression tests: `b7811c15aa5e4d451c86c74bb23247639a65500a`.

The existing timed-sleep clock began immediately even when narration was paused or waiting for its first speech progress. Pausing or restarting the provider also failed to capture elapsed playback between timer ticks. A rate change could therefore display a stale remainder and waiting time could expire the timer.

The two-file product change initializes the remaining duration and synchronizes the clock through the existing playback-session change notification. Synchronization captures elapsed time before pausing/preparation, arms a deadline only when speaking has started, and leaves an active deadline in place across subsequent progress callbacks. Synchronization is passive: only the existing timer refresh applies expiry and pauses the service, so enqueueing a replacement utterance is not interrupted reentrantly.

## Actual native evidence

On the new M4, Xcode 27.0 / Swift 6, arm64 iOS Simulator 27.2 build 24B8117:

| Run | Original test definitions | Parameterized invocations | Result |
| --- | ---: | ---: | --- |
| Unchanged source, 18:45:27 UTC | 79 passed, 5 failed / 84 | 83 passed, 5 failed / 88 | RED: exactly the five recovered sleep tests |
| Two-file candidate, 18:51:59 UTC | 84 passed / 84 | 88 passed / 88 | GREEN, zero failures or skips |

All eight original test files are byte-identical across RED and GREEN. Both runs used the same original provider-injection mocks, clock seam and assertions. The original state, callback/cancellation, audio-session, interruption, remote-ownership and service regressions ran alongside the five recovered cases. Runtime warnings in the GREEN result summary are empty.

The production sources for Apple and HTTP synthesis, TTSService, ListenBar and remote controls were not modified. Source afterimages:
- ReadrNarrationController.swift: `ef70ae7da8b99960616863959c8a3ce4a7b4ed40a3183c69e7289abf99037da1`
- ReadrNarrationPlaybackSession.swift: `652b4aeb539f09d8fa9c7e60ccc393688f132756f968400ac67259760c617625`

## Component boundary

The fixture compiles 29 complete production files and the byte-exact original static sentence-tokenizer method. Its original UIKit guard, imports, MainActor isolation and type name are retained. The full original TTSHighlightCoordinator source and exact extraction offsets/hashes are included; its unrelated TextReaderUIState instance members and highlight UI are outside this test scope.

This is native timing/state component evidence. It does not close full-app, ListenBar visual, physical audio quality, Hebrew voice quality, lock-screen or all-format acceptance. The separate whole-app CudaBuild trust gate remains open; no trust records or skip-validation flags were added.

The component uses the existing mac-storage manager and owned test watchdog. Only the two original validation-bypass command flags were removed from the owned watchdog copy; its SHA is recorded. No signing or release operation occurred.

## Preparation history and preservation

The first BFT attempt found a missing fixture dependency: the existing Locator convenience initializer resides in AIDocumentModels. Adding that complete original model file and complete ChapterBounds fixed the fixture closure; the unchanged product then compiled and produced the actual RED above.

The first candidate BFT preparation accidentally reused the initial BFT01 stdout/result-json filenames. Xcode refused the already-existing result bundle before candidate compilation. That collision overwrote the initial missing-dependency BFT console/receipt files only; the original BFT01 xcresult and original SentinelX tool receipt remain. An attempted build-log export returned “No build log available”, so the full initial console stdout is not claimed recovered. The actual native RED/GREEN logs, assertions, source hashes and results were unaffected. The collision and failed attempt are retained, and the successful candidate used unique BFT02 outputs.

Closure at 18:54:24 UTC verified controller PID99495, wrapper PID99625 and PG99625 absent, with the owned simulator Shutdown. Future RAM/disk allocation is zero. Source workspaces, caches and xcresults are preserved at the paths in the receipts.

The verified delivery packet has SHA `4d44ead3b905f3b7bb2ca07b1a111384eba1b363a22ef864f818f855a91c0b5b` (70346 bytes, 45 files); its per-file manifest was verified after transfer. The complete reproduction input map, project spec, host, original wrapper, controllers, summaries, logs, source-review boundary and real job IDs are retained here.
