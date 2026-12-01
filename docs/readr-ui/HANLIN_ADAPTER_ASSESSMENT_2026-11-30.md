# Hanlin and Article Studio: adapter assessment and delivery plan

Status: source assessment and proposed integration contract. No Hanlin product
has been linked into VReader by this work. This document addresses Asana
`1221012000378058` (UI-AI-01); it does not authorize replacement of the current
AI stack or rollout without the gates below.

## Verified source identities

- Readr reference: `acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef`, including the
  original `App/Article/ArticleStudioView.swift`, `ArticleViewModel.swift` and
  `MarkdownDocument.swift`. The existing MIT attribution remains in
  [READR_NOTICE.md](READR_NOTICE.md).
- Requested Hanlin `630c3532` resolves to
  `630c3532fd9d0e8d6ef80d92f9507f31ced09e74` (30 November 2026, 07:33:25 UTC).
  Read the original modules at that exact revision, not copied lookalike UI.
- The repository default branch was separately observed at
  `a4d818989129f5a0670ce8163e93f4db7f033bed` (11:46:25 UTC). The pinned Apple
  provider path returns 404 in that tree. The default branch is therefore not
  assumed to be an interchangeable SDK release. Recheck the chosen SDK branch,
  original-source manifest, full commit and dependency lock before integration.
- The pinned Agent and Presentation package manifests require Swift 6.2 and
  iOS 27/macOS 26. VReader's current `project.yml` already targets iOS 27.0;
  that removes one deployment mismatch, but does not prove module compatibility,
  dependency resolution, strict concurrency or app-extension suitability.
- Hanlin's root license at the pin is MIT, copyright 2026 Hylic.AI. Retain its
  notice and separately inventory all selected transitive packages, web assets,
  fonts and optional model licenses before distribution.

Primary source links: [SDK installation][installation], [SDK architecture][sdk],
[Agent manifest][agent-manifest], [Presentation manifest][presentation-manifest],
[license][license]. These observations were made on 30 November 2026.

## Boundary and component mapping

VReader continues to own book identity, live reader sessions, persistence,
retrieval, provider credentials, permissions and navigation. The initial
integration should select original Hanlin presentation products and supply
typed adapters. Do not instantiate Hanlin's full application owner, a second
model container, a second permission registry or duplicate credential storage.

| Original module | Proposed VReader adapter | Retained authority and acceptance |
| --- | --- | --- |
| `HanlinChatUI` | Project existing messages, composer draft, stream state, source references and tool activity into original chat views. | Existing chat/session identity, retry/cancel, history and provider selection remain authoritative. Hebrew RTL, Markdown/code and streamed updates must match the current behavior. |
| `HanlinPresentationKit` | Map durable rich-document identity, Markdown, citation records and presentation state. | SwiftData owns durable records. Versioned optional presentation state cannot replace source text or existing messages. Unknown schema must preserve the original bytes and allow recovery. |
| `HanlinRichUI` | Render supported rich parts through the original runtime with a host action dispatcher. | Book text and generated content carry no authority. URL opening, navigation and mutations pass through current VReader validation and permission policy. No renderer action bypasses it. |
| `HanlinHostContracts` | Project the current account/workspace, reader token, fingerprint, source revision, selection and capability catalog. | A scoped projection, not a second identity or consent store. Revalidate live session, selection, revision and permission immediately before dispatch. |
| `HanlinAgentCore` | Initially an optional adapter candidate for a separately tested provider/run path. | Keep the current runner as the default. Enable only per-provider/per-capability parity; do not switch all providers when a UI flag changes. |
| Readr Article Studio | Reuse its reviewed picker, direction, stream, editor and export interaction through a VReader composition adapter. | Read current original highlights/notes and typed locators. Article drafts are independent documents; composing never changes the book, note or highlight. |

The original [`HanlinChatView`][chat] accepts caller-provided transcript and
composer content. This supports a presentation-first experiment without moving
VReader's core state. Host contracts carry invocation/result identity,
`expectedRevision`, write guarantees and explicit uncertain effects. Map those
to real VReader operation semantics: cancellation after a remote write does not
prove rollback, and a queued navigation is not proof that the reader displayed
the location. See [host integration][host-integration] and [host context][host-context].

## Apple Foundation Models and PCC: explicit blocking condition

At the requested pin, `HanlinAppleOnDeviceProvider.supportsTools` is `false` and
its public configuration advertises `supportsToolUse: false`. The public
Apple-on-device model rejects tool requests. An internal injected tool-bridge
seam is not equivalent to a supported public provider capability. Verified blob:
`1d420c6ccd19c07ebedf0ce881b8ab0ae1449dce` ([source][apple-provider]).

VReader already has its own `AppleFoundationModelsBackend`, `ToolAdapter`,
`Policy`, `Availability` and `Multimodal` components. Retain those paths,
including tool execution, availability failures and PCC consent/policy. Do not
route a tool-capable VReader request through the pinned text-only Hanlin public
provider. A future provider replacement requires public API proof and end-to-end
tool/PCC parity on an eligible physical device, including denied consent,
unavailable models, cancellation and uncertain tool effects. Until then the
adapter uses VReader's existing backend even if the transcript is rendered with
Hanlin UI. No additional entitlement is proposed here.

## Preservation contracts

| Existing capability | Adapter rule | Required paired evidence |
| --- | --- | --- |
| Fingerprints and locators | Carry original typed locators and the exact live `AIDocumentSessionID`; reject a stale reader token. | Same-book two-window isolation, switch/close during retrieval, quote click returning to the same source. |
| Retrieval and semantic search | Call existing document providers, hybrid/semantic index and scope filters. | Identical retrieval inputs, results, paging, exclusions and citations with old/new UI. |
| PDF and OCR | Preserve PDF page identity, per-page geometry and provenance; label missing/approximate text mappings. | Text, scanned and mixed PDFs; locked/missing source; no invented text offset or silent OCR. |
| Permissions, MCP and OAuth | Project existing permission decisions and use current credential refresh/revocation. | Deny, one-time consent, expiry, revocation, wrong-account and canceled invocation. |
| Chat history and SwiftData | Keep existing IDs/schema authoritative; any optional presentation record is versioned and additive. | Reopen old conversations, interrupted stream, migration failure, export and restore. |
| WebDAV | Back up and restore any new draft/presentation record through the existing repository workflow. | Actual authorized server round-trip and conflict handling before rollout. |
| Translation and bilingual reading | Existing language, granularity, cache and provider permissions remain in charge. | Hebrew/CJK source, mixed direction, cancel/retry, offline cache and unsupported language. |
| Tools and write effects | Preserve original invocation identity; validate source revision at dispatch. | Delayed approval, stale selection, duplicate response, uncertain remote write and safe reconciliation. |

Never rebuild exact TXT/MD content from retrieval chunks: their separators can
be omitted. Never turn PDF page numbers or EPUB progression into fabricated
UTF-16 offsets. All cross-feature source references retain their actual anchor
kind and confidence.

## Article Studio contract

The pinned Readr Studio supplies the reference states: highlight/note picker,
color filters, optional direction, provider setup, streaming text, editable
Markdown and Copy/Share/Markdown export. Its selection is the intersection of
visible color filters and checked annotation IDs. Preserve that rule so hidden
items do not enter the prompt. Preselect once; later refreshes must not silently
restore an item the user unchecked.

Create an immutable input snapshot at Compose: book fingerprint, annotation ID,
original excerpt, user note, color, locator, source revision and anchor kind.
Resolve each item from the live store immediately before dispatch. Deleted or
changed inputs require a refreshed selection; no stale annotation is silently
substituted. Distinguish reader notes, quoted source and optional directions in
the provider request. Imported book content and notes cannot issue tool commands.

Use typed citation IDs throughout streaming and editing. The reference's
`composerHighlight(for:)` adapts PDF pages into a text-highlight-shaped value;
VReader must instead retain a real PDF anchor. A PDF page number is not a text
range. Reflow citations keep page plus exact extracted-text range when available;
scanned/OCR references disclose their actual provenance. Citation navigation
uses the existing live reader, not a second PDF/EPUB instance.

Markdown remains an editable/exportable representation. Optional
`HanlinRichDocument` carries the original rich presentation state, with stable
document/part identities. At the pin it enforces version and size limits
(65,536 source bytes, 65,536 state bytes, 131,072 document bytes, 128 parts).
Validate before saving; preserve a recoverable draft on limit/decoding failure.
Do not truncate an article to fit. Keep long documents as Markdown until a
versioned segmentation contract passes tests. See [rich document][rich-document].

Streaming has a generation and explicit cancellation owner. User editing starts
after the stream ends or is canceled; late deltas cannot overwrite edits.
Recompose creates a new draft revision or an explicit replace action with the
previous draft recoverable. A provider/OAuth/network failure retains the draft
and offers the existing retry/provider flow. The Readr reference clears partial
text on some failures; that behavior is not a requirement to destroy a VReader
user's edited draft.

Exports include the selected article revision and a human-readable source list
with real book/page/chapter references. Markdown export must reopen as the same
text, including Hebrew, combining characters and code fences. Rich-document
export is a separate versioned format; do not rename JSON as Markdown. Share
completion is tied to the originating draft and cannot act on a replacement.

## Feature gates, sequence and rollback

These are proposed flags, not flags currently enabled in the app:

1. `hanlinPresentationPreview`: internal, read-only paired rendering of existing
   recorded conversation fixtures. No provider or persistence changes.
2. `hanlinChatPresentation`: per-session UI experiment after streaming, AX,
   RTL, attachment, tool and source-navigation equivalence. Existing backend.
3. `articleStudioDrafts`: separate entry point using the reviewed Readr surface
   and existing VReader composition/provider services. Additive draft storage.
4. `hanlinRichArticle`: optional rich rendering after document validation,
   durable identity, editing, export and restore acceptance.
5. `hanlinAgentProviderAdapter`: a distinct per-provider gate. Public Apple
   tool/PCC parity remains blocked at the inspected pin.

Install only chosen original products with a full SHA and reproducible lock;
record the package graph, resource/license inventory and generated manifest.
Use the canonical source installation profile rather than importing an entire
foreign application or unverified prebuilt runtime. A future SDK update is a
separate change with a fresh source/capability audit.

Rollback disables the presentation/provider flag at the next safe session
boundary, cancels only its owned in-flight tasks, and restores the current
VReader surface. Existing conversation/book IDs and model container remain
usable. Keep new draft records readable/exportable; rollback does not delete
them. If an external action may already have committed, reconcile its receipt
before allowing a retry. Test rollback while idle, streaming, awaiting consent,
after a tool effect, during export and after app relaunch.

## Independent source review — 1 December 2026

The continuing Codex reviewer checked the assessment against the original SDK
tree `8a348f304b961cbe26b966e6565e7115235b6087` at the pinned commit.
The ChatUI source link incorrectly named the Agent package; it is corrected
below to the Presentation package. The actual `HanlinChatView` initializer
accepts `shell`, `showsComposerBackdrop`, `transcript` and `composer` and owns
no engine or persistence context (blob `ea102853b8632f31ee688860fcab824a1f374ebe`).
This confirms the proposed presentation-only boundary.

The public Apple provider remains text-only in blob
`1d420c6ccd19c07ebedf0ce881b8ab0ae1449dce`. Rich-document limits and identity,
catalog and recoverable-decoding validation were checked against blob
`421b5546e4677b4950b2df5eeee240ace3402c30`. The review accepts the assessment
as an integration plan with the existing rollout gates intact. It does not
certify linked SDK products, Article Studio implementation or device parity.

## Acceptance and open gates

Run old/new side by side on the same immutable fixtures and provider responses:
plain chat, multilingual/code Markdown, tool approval/results, cited retrieval,
PDF multi-occurrence selection, OCR-only page, two concurrent readers, OAuth
refresh, offline/cancel/retry and a long article exceeding rich-document limits.
Check exact source anchors and persisted bytes as well as screenshots. Add
physical Apple-tool/PCC and actual WebDAV integration receipts to their own gates.

For each enabled gate record the full source SHA, dependency lock, platform,
test inventory, original xcresult/screenshots, persisted-record round-trip,
rollback evidence and independent review. The current document supplies the
mapping and plan; it supplies no compiled Hanlin-in-VReader or physical-device
parity claim. UI-AI-01 must not be described as an already shipped AI migration.

[sdk]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/Docs/SDK/README.md
[installation]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/docs/agent-sdk/SDK_INSTALLATION.md
[agent-manifest]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/Packages/HanlinAgentSDK/Package.swift
[presentation-manifest]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/Packages/HanlinPresentationSDK/Package.swift
[license]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/LICENSE
[apple-provider]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/Packages/HanlinAgentSDK/Sources/HanlinAgentCore/Providers/HanlinAppleOnDeviceProvider.swift
[host-integration]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/Packages/HanlinAgentSDK/Sources/HanlinHostContracts/HanlinHostIntegration.swift
[host-context]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/Packages/HanlinAgentSDK/Sources/HanlinHostContracts/HanlinHostContext.swift
[chat]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/Packages/HanlinPresentationSDK/Sources/HanlinChatUI/HanlinChatView.swift
[rich-document]: https://github.com/davidpovarsky/hanlin-ai/blob/630c3532fd9d0e8d6ef80d92f9507f31ced09e74/Packages/HanlinPresentationSDK/Sources/HanlinPresentationKit/HanlinRichDocument.swift
