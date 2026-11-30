# Readr listening and optional Kokoro runtime assessment

Scope: Asana `1221011649540767` (UI-LISTEN-01). The current implementation
extends VReader's existing System/HTTP speech services and Readr ListenBar.
Kokoro is evaluated separately; no new MLX/Core ML speech runtime, model
download or language promise is introduced by the UI work.

## Source and runtime decision

Readr `acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef` is the source reference for
`ListenBar`, `NarrationModel`, `NarrationController`, `ReadrVoiceEngine`,
`MLXKokoroSpeechEngine`, `ReadrVoiceAudioCache` and sleep behavior. Its iOS
implementation routes Readr Voice to MLX, while the Mac path uses Core ML.
The original code restricts its offered Readr Voice runtime to supported
language/platform combinations. Its download estimates are about 104 MB for
the Mac route and 410 MB for the iOS route (weights, voices and pronunciation
assets). These are comments/UI estimates in the pinned reference, not measured
VReader downloads, working-set memory or current upstream package sizes.

The [upstream Kokoro voice inventory][voices] lists American/British English,
Japanese, Mandarin, Spanish, French, Hindi, Italian and Brazilian Portuguese.
Hebrew is absent. That inventory does not establish equally capable text
frontends for every runtime. VReader must not advertise Kokoro Hebrew support.
Keep an installed compatible System voice or the user's configured HTTP service
available for Hebrew, and report an unavailable voice rather than claiming that
an English voice is Hebrew speech.

Current [FluidAudio documentation][ane] describes an opt-in v3 runtime, distinct
from its legacy path, with English/Japanese/Mandarin variants and OS-dependent
compute routing. Its own documentation says physical iOS inference/stability is
not validated by simulator tests or compilation. It also records OS 27 GPU
failure routes. The pinned Readr comments about earlier OS failures are useful
history, not a current compatibility guarantee. Do not choose a runtime solely
from its desktop latency table or assume an OS update fixes device behavior.

Recommendation: finish the existing speech UI and source/cancellation contracts
first. Treat any Kokoro runtime as a later opt-in engine behind a separate flag,
with exact dependency/model pins and physical-device acceptance. This follows
the explicit UI-first/runtime-separate requirement in the Asana task.

## License and artifact inventory

| Layer | Verified source status | Distribution gate |
| --- | --- | --- |
| Readr presentation/reference code | MIT notice retained in `READR_NOTICE.md`. | Preserve attribution for reused original code and visual components. |
| Kokoro-82M base model | Upstream model repository labels Apache-2.0. | Pin exact model revision, manifest and weights hash; retain license/notice. |
| `mlx-audio-swift` runtime | Original repository license is MIT. | Audit the selected revision and transitive native dependencies, not just the top-level package. |
| FluidAudio candidate | An alternative implementation, not selected or linked by this work. | Freeze its actual code/model profile and inspect all licenses before adoption. |
| Voice packs, G2P and dictionaries | They are separate assets; no complete VReader asset manifest exists yet. | Verify each selected asset's license/provenance, download location, bytes and hash; unresolved items block packaging. |
| Generated/cache audio | No Kokoro cache created by this task. | Scope cache to source/voice/model identity, protect private book content, define deletion and backup behavior. |

Primary evidence: [model repository][model], [MLX runtime license][mlx-license],
[FluidAudio project][fluid]. A permissive code license is not an inventory of
every downloadable voice, tokenizer or pronunciation dictionary.

## Required source and playback invariants

System and HTTP providers remain independently selectable. Show only controls
that affect the selected provider. System voice/rate controls use the actual
available voice list and speech rate; a configured HTTP voice is not silently
replaced or assigned unsupported rate behavior.

TXT uses its exact decoded text; Markdown uses its exact rendered text. Their
cursor domain is UTF-16 in that corresponding source, not raw file bytes and
not Markdown markup. Source ranges compose with the existing chapter/bilingual
mapping. PDF uses the current live unlocked document and real page spans. A
scanned current page produces a specific unavailable message, without silently
jumping ahead or launching OCR. Readium uses real resource identity and native
quote/context when uniquely resolvable; approximate progression is explicitly
described. Legacy EPUB uses the already-open parser and resource boundaries.
Selection narration preserves the exact selected string and treats its offset
as document-global only when the native range is actually known.

Cancellation owns the real utterance identity, source-load generation and reader
session. A delayed failure/cancel from utterance A cannot stop B; a delayed
source extraction cannot override a selected-text start or a closed reader.
Sleep-at-chapter-end stops at a real mapped chapter boundary. Sentence skip and
voice/rate changes preserve a valid Unicode boundary and the user's paused
state. No elapsed seconds or duration are fabricated from text positions.

Now Playing handlers and metadata belong to one active narrator. Another
reader cannot remove their targets or deactivate its audio session. Calls and
route interruptions pause/resume only when prior play intent, generation and
system resume permission still match; an explicit pause/stop takes precedence.
Headphone disconnection pauses. Background audio uses the existing public audio
session and the app's required audio background mode; it does not require a
new unrelated entitlement.

## Optional engine download and fallback contract

Before a future engine can be enabled, define a manifest with exact versions,
asset checksums, compressed bytes, expanded/compiled bytes and staging-space
needs. Resolve that manifest before displaying a size. Download only after the
user chooses the optional engine; support cancellation, resumable verified
chunks, insufficient storage, network failure and a corrupt/partial cache.
Publish a model-ready state only after the complete profile is verified and
the selected runtime can load it. Do not remove the current provider while
preparing an optional engine.

After setup, a fully cached supported model must synthesize in airplane mode.
A missing model offline reports the missing dependency; it does not pretend a
download completed. Cache keys include book/source revision, sentence text,
model/voice revision and any synthesis-affecting options. Bound memory and
disk growth and preserve a recoverable cursor through eviction. Do not upload
private generated audio or model credentials into general evidence archives.

Fallback must be explicit: report that the selected optional voice failed and
let the reader select the existing System/HTTP path. Preserve the same source
anchor and avoid duplicating a spoken passage on restart. Never silently
switch a local/offline request to a network provider. Background policy is
runtime-specific; foreground GPU success does not prove background eligibility.

## Reproducible measurement protocol

Record the final app/source/adapter hashes, device model, OS build, voice ID,
language, provider settings, battery/thermal state and exact fixture SHA for
every measurement. A simulator timing is labeled a simulator timing. Synthetic
service tests verify transport/state; they cannot establish audible quality,
physical energy, Bluetooth behavior or Neural Engine/GPU stability.

| Workload | Measurement | Acceptance evidence |
| --- | --- | --- |
| Hebrew text with niqqud, emoji, mixed LTR and repeated phrases | First audio, exact sentence cursor, word boundaries, skip and resume. | Real System/authorized HTTP playback on an available device; selected voice/language and output observations retained. |
| Long book: at least 30 minutes, plus a sustained two-hour device run | RSS/peak memory, growth trend, CPU/energy, thermal state, battery delta, source progress and gaps. | Instrumented device trace and start/end environment. Compare to the same provider/fixture on the baseline. No invented fixed battery percentage. |
| Foreground → lock screen → background → foreground | Playback continuity, remote play/pause/skip/rate, cursor and metadata ownership. | Device event log and screenshots where meaningful; no progress jumps or duplicate playback. |
| Phone call/interruption and output removal | User pause/stop wins over delayed system resume; disconnect pauses. | Actual device event plus deterministic injected-event regression for race coverage. |
| Current PDF page/selection, mixed text/image PDF and EPUB chapter change | Correct page/resource, no false UTF-16 mapping, scan message and boundary follow. | Same native fixture, real navigation and persisted locator checks. |
| Optional Kokoro cold/warm/offline | Download/compile/storage, first audio, real-time factor, peak memory and safe compute route. | Exact model/runtime pins on physical hardware; currently an unopened runtime gate. |
| Optional runtime error/corrupt asset/cancel | No stale playback or silent provider substitution; recovery at same source. | Verified failure injection and restored original provider. |

For energy comparisons, use the same brightness, output route, network mode,
background conditions and fixture duration; repeat only if thermal/background
noise invalidates the measurement. Keep raw traces and actual elapsed times.
Separate network latency from synthesis and playback latency. Measure preparation
and extraction as well as synthesis so whole-book loading costs remain visible.

## Evidence state

The license/language/source assessment above is complete at the inspected
sources. Source tests and UI integration are tracked in the master execution
ledger and are not automatically native passes. No Kokoro model was downloaded,
no optional inference runtime was enabled, and no physical Hebrew battery or
memory measurement is claimed by this document. Availability of a connected
physical device is checked independently by the sole native test owner; missing
device evidence remains an explicit acceptance gate rather than a simulated pass.

[voices]: https://huggingface.co/hexgrad/Kokoro-82M/blob/main/VOICES.md
[model]: https://huggingface.co/hexgrad/Kokoro-82M/tree/main
[mlx-license]: https://github.com/Blaizzy/mlx-audio-swift/blob/main/LICENSE
[fluid]: https://github.com/FluidInference/FluidAudio
[ane]: https://github.com/FluidInference/FluidAudio/blob/main/Documentation/TTS/KokoroAne.md
