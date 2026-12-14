# Native custom-cover minimum-pixel fix — 2026-12-14

## Result

A real native UIKit run reproduced both proposed failures before changing the product: 18 tests executed, 16 existing cases passed, and the 1×2048 and 2048×1 cases each failed with CustomCoverError.encodingFailed. After the two-line product change, the identical 18 tests passed, with zero skips.

The original resize calculation rounded the minor dimension down to zero. The fix clamps each rounded output dimension to at least one pixel. The 512-pixel maximum, no-upscaling path, scale 1 rendering, JPEG encoding, sanitized fingerprint path and all persistence/cache/network behavior are unchanged.

## Source and test scope

Base: dda99f5051e49b3f456d68916f935a8ecf3eeb05.

Product source: vreader/Services/CustomCoverStore.swift, exactly two changed lines.
- Baseline full-file SHA256: 41f0ed3df34d6032731c719a9dd3156e8277838fbe6281804082faf6cd66211f
- Candidate full-file SHA256: c59db6717aa9a122fe3580ad1280b1603389bbec7459a6e0b64236f89b8241e6
- Baseline complete CustomCoverStore/CustomCoverError UIKit block: 48b2e088b0234408ecebdccb712d80fd91f13d7d5d4082f948295693601e0b03
- Candidate same complete block: 46e8016d0d0e14f815cbcd6c4d19ecba0bb9f6528d163b807caa26feee728809

The full test file retains all 20 original tests and adds the two recovered regressions (22 methods, SHA256 ad4e610be26dbe5d1de106e2ec53f42d206ad74b9de3fedba101dcc30b61c609). The native component contains 18 actual local-cover tests: 16 original methods plus both regressions. Four PDF-preview/network consumer methods are excluded explicitly in the manifest and have NOT been claimed as run here. Product code in this component is the complete original UIKit enum/error block, not a substitute renderer, store, filesystem, or encoding implementation.

## Native execution

New Mac1 M4, macOS27.2.1; Xcode27.0, iOS Simulator SDK27.0; real iOS27.2 simulator runtime24B8117, arm64 iPhone17Pro.
- RED: job_1525cd0d421e, 2026-12-14 18:05:35–18:06:49 UTC; 18 total /16 passed /2 failed /0 skipped.
- GREEN: job_4ecd3fd0f89d, 18:10:22–18:11:25 UTC; 18 total /18 passed /0 failed /0 skipped.
- Both BFT phases succeeded using the original mac-storage manager. Configuration Release with -Onone and testability; no signing.
- Original exact-PID watchdog retained, with plugin/macro validation bypass flags removed. No trust record or reporting infrastructure changed.
- Original owner simulator6957EB1B-8EB7-40C9-AAC6-93C4F1A49EE6 was shut down successfully after both runs.
- Independent closure at18:12:42 UTC observed owned child PIDs77401,82701,80159 absent, remaining phase RAM/NEW0; all source/caches/evidence retained.

This proves the native cover-store edge and its focused regressions. It is not full-app acceptance, PhotosPicker acceptance, all cover formats, UI screenshot approval, or resolution of the separately gated full-app CudaBuild validation.

## Evidence and replay

The delivery manifest hashes the exact native sources, unchanged tests, owned controllers, original watchdog, build receipts, RED/GREEN logs and xcresult summaries. Full xcresult bundles remain in the owned Mac workspace under evidence. The controllers record the actual original manager commands, source hashes, exact test plan and finite resource forecasts. Paths are intentionally owner-specific; use a new isolated workspace/device for a new replay and revalidate source/tool/resource state first.

Real identity: Omer under Ariel, conv-7f1757a35c5a4a8eb58c62eff20d30ae, agent-26eb42eaf81c44739e2c70ec8cf8e218, run chat-89b83ec89c5c4d83b03636a53161adec.
