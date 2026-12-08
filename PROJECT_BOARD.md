# Project Board

This is a living working-memory document for this repository.
It is intentionally lightweight. Humans and coding agents should update it when useful discoveries, ideas, plans, optimizations, problems, or follow-up work arise during normal development.
Do not turn this into a duplicate issue tracker or a dump of temporary thoughts.

## Inbox

Quick captures that still need classification.

## Ideas & Opportunities

Potential improvements, features, optimizations, or architectural ideas.

## Discoveries & Tips

Useful technical discoveries, undocumented behavior, shortcuts, implementation tricks, platform behavior, or reusable knowledge discovered while working.

- 2026-11-27: The Readr interface branch can restyle VReader through existing
  library/chrome/sheet components. `ReadrDesign` and `ReadrPalette` isolate
  appearance from the five persisted reading themes and engine mappings.
  See `docs/readr-ui/` for the reference catalog and preservation audit.
- 2026-11-29: Readr's iOS component hierarchy uses native split navigation,
  toolbar groups and anchored popovers; its macOS custom sidebar is not an iOS
  implementation template. Source labels can differ from the user's supplied
  screenshots. The evidence priority and explicit adaptations are recorded in
  `docs/readr-ui/COMPONENT_PARITY_2026-11-29.md`.

- 2026-12-08: A stable PDFView identity, page and zoom do not prove a stable
  within-page viewport. Native acceptance compares a real source-page link
  rectangle through thumbnail and size changes. Memory diagnostics must count
  the production `ReadrPDFViewportView` subclass as well as exact PDFKit classes.
  See the native viewport section in `docs/architecture.md`.

- 2026-12-08: PDFDestination page-space values alone did not preserve a
  measured link position across a native resize. Use separate page/view
  geometry anchors; retain ReadingSession navigation semantics. The first
  matched verification keeps the original geometry and UI test bytes, because
  adding diagnostic coordinate getters can itself request PDFKit layout.
  Source6ca native failures remain recorded: 51/53 methods, 66/68 invocations,
  and the actual viewport UI 0/1. The coordinate correction is pending native
  acceptance, and the weak-lifetime failure remains independently open.

## Experiments / Investigations

Things worth testing or researching before deciding whether to implement them.

## Open Questions

Important unresolved questions or uncertainties.

- Corrective Readr UI acceptance is still pending. Historical512-test results
  belong to the rejected layout. Use fresh source-linked builds, native UI
  interaction results and directly reviewed screenshots for the correction.

## Planned / Todo

Concrete work that is worth doing but is not part of the current task.

Use Markdown checkboxes where useful:

- [ ] Example item

## Done

Completed items that are still useful to retain because they document an important decision, discovery, or implementation.

- [x] Mac build access recovered through the authorized Oracle host's existing
  `mac-builder` SSH connection; a separate Mac connector inventory entry is
  unnecessary. One agent owns builds and each simulator, preventing test/UI
  contention. Private Git bundles support the same lane while public source
  publication awaits destination-specific approval.

Example:

- [x] Example improvement
  - Implemented: YYYY-MM-DD
  - Commit/PR: ...
  - Notes: ...

## Archive

Older completed/superseded items that still have historical value.

## PDF strip restoration — diagnostic follow-up

- Closed whole82d viewport UI remains **0/1**. Strip collapse retained the link point; restoration displaced it by (−246.5, +203). Same PDFView/document/page/scale/bounds do not establish preservation of the within-page position.
- Additive mounted native strip unit: source frozen, **not compiled or run at this packet's cutoff**. Existing geometry and ownership assertions are preserved.
- Optional DEBUG trace v003: source frozen, **not compiled or run at this packet's cutoff**. Use the unchanged viewport UI selector with the explicit app environment flag; report any result as instrumented.
- Next evidence needed: ordered layout/assignment/offset records spanning restoration, actual link/page assertions, and a separate uninstrumented acceptance after any justified product correction. Native thumbnail tap behavior remains covered by its existing dedicated lifecycle UI gate.
- Three isolated old53e ownership controls, combined82d weak failure, original 1357/1360 and 19/21 results remain separate. No prior failure is converted to a pass.
- The newly closed six-close82d case was reported by root as **0/1 before graph capture**, with an All Books navigation failure and one Publishing warning; this addendum has not independently read that case and grants no memory acceptance.


## PDF diagnostic continuation — closed whole6fd evidence

- Source540061 / manifest30182c3: actual whole-product transfer verified580 entries.
  Unit scope34/35 methods and45/46 invocations passed,0skips; one mounted-strip
  invocation failed four Y expectations (absolute32points). Original assertions
  are unchanged; the stronger mounted test remains open.
- Original viewport UI0/1, one Publishing warning, rotation not reached.
  Scroll offset changes after thumbnail.layout.exit437 and before geometry.begin438
  in1.282833ms, with unchanged document geometry and zoom. Causal API remains unknown.
  New attached-link delta(-246.5,+954.5) is distinct from old82d(-246.5,+203).
  Three actual screenshots were reviewed; all precede the failure.
- Whole6fd six-close UI passed1/1 with0skips and one Publishing warning.
  Seven original witnesses match PID72387; graph c0b981c3f1600a46e0c53bc4d022ec1b137a1a00077201b9aaf697008c0331bf
  was captured after six closes. Root physical closure e821a06a449c641874b364bad84a0e2e8eef11aef839c7a89d2cd215801e0422
  verifies the six known native/capture processes absent twice. Offline graph
  analysis remains pending; prior All Books and weak-lifetime failures are preserved.
- New DEBUG-only observation-stack and witness-prelude source is not yet built
  or run at intake. It retains bounded strings, not UIKit/PDFKit objects; no
  KVO/delegate or queued restore. Root must distinguish observation from causality.
- Retaining the native thumbnail branch is an isolated, unapplied candidate.
  It could avoid repeated recreation but does not by itself fix first attachment
  or the existing mounted recreation oracle. No release acceptance follows from it.


### Candidate for the zero-size thumbnail connection

- The actual native PDFThumbnailView is now initialized with the current finite,
  positive PDFView width and original116-point height before the document is
  connected. Unsized/nil connections keep the previous zero-frame fallback.
  The caller still sets final geometry; no delayed correction is added.
- This is a narrowly scoped, unverified product hypothesis. The mounted32-point
  failure and original75ee UI assertion remain unchanged. Run affected native
  geometry/ownership and the original UI before treating it as a correction.
  Record an unsuccessful hypothesis as such; do not replace the expected anchor.


## Closed whole1a9 and next native offset evidence

- Initial positive thumbnail frame did not fix the actual mounted factory:
 34/35 methods,45/46 invocations; one invocation has four32-point Y errors.
 Original viewport UI0/1 with Publishing1, rotation not reached. Closed70de
 confirms all five owned native processes absent twice and binaries unchanged.
- Actual offset drift occurs in1.420791668ms between scalar560 and561 after
 stable thumbnail.layout.exit. Geometry/identities/scale remain unchanged;
 the captured stack is an observation site, not a proven setter.
- The next DEBUG prior/change helper is opt-in and bounded4/phase,12 total.
 It observes no strong PDF ownership and performs no navigation or correction.
 Actual KVO delivery is unproven at this source intake. Empty/capped evidence
 cannot qualify a fix; original UI and all unit assertions are unchanged.
- Three actual whole1a9 screenshots were reviewed before the failure only.
 No after-failure or rotation visual acceptance is inferred. QA remains open.


## Native thumbnail layout coordination — 2026-12-08

- Actual e265 prior/change KVO identified a native thumbnail child layout →
  PDFView page-navigation → scroll-offset change after the outer layout ended.
  The original UI remains0/1; rotation was not reached. The three later captured
  setters had zero delta; earlier scheduling is not established.
- A synchronous public-layout candidate now drains the known native thumbnail
  during window attachment and the existing PDF geometry settle. The weak
  association preserves ownership; ordinary thumbnail navigation keeps control.
  Existing mounted/UI tests stay unchanged. Pending subtree layout is covered
  by the API contract; later scheduled work still requires native acceptance.
  See architecture section and KVO report68ae9644. No1067 release acceptance.


## PDF portrait follow-up — diagnostic coverage, 2026-12-08

- Whole67a/source4f7: original18 methods/20 invocations passed; original UI
  remount now preserves the actual link point. Portrait still fails by
  (-292.5,+954.5), in both trace-off and trace-on runs; return-wide not reached.
  Publishing1 and historical broad1357/1360/weak-lifetime failures stay open.
- Closed0ccd scalar: capture612 and settle616 are valid/unclamped;618 still has
  the correct offset,619 first observes drift0.6813ms later. Phase4 KVO4/4 was
  already exhausted; no captured portrait setter. Do not reuse the earlier
  remount scrubber stack as portrait attribution.
- DEBUG diagnostic phase predicate now includes real outer positive finite
  size changes, retaining4/phase12global and existing thumbnail-exit arming.
  It changes no reader behavior. One additive real-native width-ordering test
  covers the gap between PDF-only resize and fixed-width mounted-strip tests.
  Original methods/assertions and75ee UI remain preserved; new source is not
  compiled or natively verified at this intake.
- Source4f7 capsule842a9489 was encrypted, read back, downloaded and freshly
  restored with55 metadata entries: receipt162029516de3a6b2e041903d9bef887c49cb53f9be525cf8a7dbcae48aa8d235.
  It depends on priorac5f; all originals and prior failures remain retained.
- Next: compile diagnostic/test addition, verify affected native cases, obtain
  the actual portrait setter, apply only a justified correction, then re-run
  ordinary UI and mounted memory gates. MASTER remains open; no1067 acceptance.

## PDF portrait follow-up — bounded size-scope experiment (2026-12-08)

- Actual d593/source158cea/whole-a05f native19: 18/19 methods, 20/21
  invocations passed; the new width-order method failed 64 coordinate
  expectations. All original18 methods/20 invocations passed. Both sibling
  orders remain failing; source-order inference is not a setter stack.
  Closed audit a49129a3 / manifest4d0dbb3d retains all failures.
- Actual portrait KVO phase28 prior23→change24 records offset
  (247,28964.5)→(539.5,28010), same live PDF/document/page16/manual scale.
  Native thumbnail child layout calls scrubber update→PDFView navigation
  →scrollRectToVisible under adaptive split-column layout. It occurs46.066ms
  after the stable500x116 strip-layout exit624. Formal closed trace/physical
  custody remains a separate required receipt; no case pass is inferred.
- Candidate56c4255b / patch6faeae9c adds only an eligible synchronous
  thumbnail frame/bounds size scope, reusing viewportbf404. It is justified
  as a minimal real-native experiment; later independent child layout may
  still escape it. Existing navigation,705b tests and original75ee UI stay
  unchanged. No all-layout interception, queued restore or new stored owner.
- Next gates: unchanged native19, original portrait/return-wide UI, and real
  later thumbnail navigation. Do not substitute source checks or a limited
  unit pass for these outcomes. Prior broad1357/1360, ownership and Publishing
  failures remain open; MASTER and build1067 acceptance remain ungranted.

## PDF common native surface candidate (2026-12-08)

- Actual ef5 native19 passed 19 methods / 21 invocations. Its ordinary and
  diagnostic viewport UI both remain failed 0/1. Causal361fe shows an exact
  first correction followed by a second native displacement 17.660ms later;
  closed traceeab027/physicalfc9133 retain the evidence.
- Candidate b2e4b04f / manifest7977cdbc, independently reviewed2a27457d, gives
  the existing PDF and original thumbnail one owned native layout parent.
  Hide disconnects/removes the strip; show recreates through the same factory.
  Existing PDF lifecycle, chrome and Reading View interaction gates remain.
  PDF-only overlays and bilingual-before-strip geometry remain explicit.
- Four existing product files and two additive production-host tests change;
  all 19 original test methods and 21 invocations remain byte-preserved.
  Proposed native21 / 23 invocations are NOT RUN at source intake.
- Required: actual affected native tests, original trace-OFF portrait and wide
  return, a real later thumbnail tap, accessibility/footer/TTS and lifetime
  checks. No source-only or programmatic navigation substitute is accepted.
  Historical broad1357/1360, original UI failures, Publishing and memory gaps
  remain documented. MASTER stays open; release1067 remains blocked.
