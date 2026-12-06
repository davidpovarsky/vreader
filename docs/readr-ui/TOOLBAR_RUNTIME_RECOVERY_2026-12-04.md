# Native reader toolbar runtime recovery

Candidate 1285641 compiled but failed first real seeded TXT open and timed out during teardown.
Historical 1053/1054 samples record UIKit hosting-view trait/layout recursion.
The follow-up isolates document theme traits from toolbar and inspector hosts,
uses Readr's native navigation title, keeps the native ToolbarItem groups,
and binds the original inspector to a stable State synchronized on route changes.
The native PDF thumbnail preference remains in the existing AppStorage key.
No reader engine, persisted record, provider, or library navigation contract changes.

This is a candidate correction, not runtime acceptance. Verify a real TXT/PDF
open before the focused toolbar, inspector, Appearance, Contents, search and RTL gates.


## Follow-up 2026-12-05

The 1afb2178 build completed (exit 0). Its live TXT test opened the
reader, captured two content witnesses, opened Contents, transferred to
Search, found real results, cleared/dismissed and reopened Search. It
failed at the same-process foreground assertion when the debug URL
requested Search with the system toolbar hidden. The runner then timed
out; no official test pass is claimed. The screenshot after teardown
shows the simulator home screen, not proof of the exact failure cause.

The next correction gives explicit search requests one frozen native
presentation owner: the original toolbar popover with visible chrome,
or a reader-owned sheet with hidden chrome. Both use the same SearchView
and coordinator. The existing strict same-process/content assertions
remain and a new assertion checks that hidden chrome stays hidden.
The new correction is unverified until native testing completes.


The independent 1afb217 native-groups test reached all native toolbar,
button reachability, sidebar continuity, width, row and separation
assertions. Its next assertion failed because the progress footer was
84pt rather than at most 72pt. The footer was adding the window bottom
inset even in the wide native navigation container. Preserve the
44pt interactive scrubber/readout, use the existing 8pt margin within
the native safe area, and retain the standalone-host fallback. The
new runtime gate must prove the geometry; do not weaken the test.


## 2026-12-06 — native presentation ownership

6188f9e passed the complete native-group structural gate on iPadOS 27.2.
The completed TXT xcresult, recovered after the runner timeout, contains
the earlier successful Contents-to-Search visibility and geometry assertions,
followed by a failure waiting for actual search results. Failure-period AX
snapshots show the original Contents panel again (not the Search field),
so this is not evidence that FTS itself failed. A grouped system toolbar
presentation may be losing its anchor or restoring an old item during a
successor presentation. The exact UIKit trigger is not established.

Keep direct Search taps on the original native toolbar anchor. Contents CTA
handoffs use the existing reader-owned native sheet after completed
dismissal, since that request has no direct Search button gesture/anchor.
Framework binding writebacks may dismiss a route but cannot reopen one.
The focused tests now assert that Contents stays dismissed and the actual
search field receives the query after typing, without weakening result or
same-process requirements. Sheet geometry remains checked; direct toolbar
search still checks its real anchor. Native validation is required.


The recovered exact 6188f9e products passed the PDF Notes Inspector
gate (one official XCTest pass, zero failures), including real toolbar
dismissal and unchanged original page. The longer PDF reading test
reached exact page-17 search, Reading view, native selection, note editor,
save, and a unique persisted note in the Inspector. Its next assertion
still demanded the former explicit Done button in a wide Inspector.
Use the already-tested native dismissal helper instead, and additionally
assert the original reading page after dismissal. Keep all remaining
navigation, source content and process-reopen assertions. This change
is test-only; it has not yet passed the longer lifecycle gate.


The independent PDF Contents gate on 6188f9e reached a real bookmark
creation at page 17. Failure AX explicitly placed Bookmarks at y=572
and the containing popover at y=770. The control existed but was scrolled
outside its viewport. Preserve the native popover and existing rows,
separate the fixed heading/anchors/filter from the scrollable rows,
measure their combined height, and avoid automatic repeated jumps that
override a user-selected section. The UI test now verifies the header
stays inside the popover before and after scrolling. Pending native gate.


The Hebrew PDF gate reached page 17 by actual search, but its old
assertion expected a custom Shown/Hidden accessibilityValue from a
native toolbar Toggle. The captured RTL AX hierarchy instead exposes
the action label "Show page thumbnails" and no custom value. Retain
the original native Toggle. Recognize its explicit action label or
value, reject conflicting states, and still require the real strip
to mount/dismantle and the original page/zoom to survive. This is a
test adaptation, not proof of a successful toggle or RTL lifecycle.

## 2026-12-06 — integrated 95b5491 acceptance

Actual build exit 0, three of six focused UI gates passed (TXT
Contents→Search, native groups/footer, PDF Inspector). PDF Contents
now keeps its controls in the visible popover and creates the real
page-17 bookmark; the context menu did not expose Rename and the
failure AX no longer contained the Contents panel. Use a direct native
pencil action for VReader's additional rename capability, retaining
the Readr-style jump and remove buttons.

The Hebrew gate successfully opens the actual thumbnail strip and
verifies RTL toolbar ordering, but PDFKit's scale stayed at
1.435483870967742 with autoScales=true after a real pinch. Restrict the
page-capsule overlay to the bottom, observe actual native pinch
gestures, and permit manual zoom through the existing public PDFView
scale API only if the native recognizer fails to apply it. No second
PDF renderer or fake state.

The longer PDF reading gate now reaches note persistence, page turns,
search, Original/Reading transitions and process reopen on page 17.
The final Original transition reported page 18. Keep the source page
through native toolbar/thumbnail layout changes via one document-scoped
return request and publish the actual PDFKit page after settlement.
The new candidate is not accepted until real focused tests pass.


## 2026-12-06 — f2e6b7b runtime evidence

Build passed. TXT handoff passed again. PDF bookmark lifecycle now
passed the real rename, outline filter/destination, persisted bookmark
after process reopen, and actual removal; it failed on two AX nodes
carrying bookmarkEmptyState because the identifier propagated to the
two guidance texts. Give the guidance one accessible container.

The native RTL PDF gate proved real pinch scale 1.43548 -> 2.25956,
manual mode, same page 17, same PDFView/document, same zoom after
thumbnail hide/show and portrait/landscape rotation. The following
native resize produced a 799pt window, not the required <700pt window.
The old drag requested 885pt from pre-rotation geometry; use current
window geometry and a bounded 610pt-target native drag, retaining the
strict actual-width boundary and all PDFKit state assertions.

The following reading, native-groups and notes gates ran in that
resized simulator window (the group gate explicitly observed
799x834 rather than full-screen landscape). Reading/notes reported
page 2 initially. No root cause is yet proven for that initial-page
failure. Re-run on a fresh dedicated simulator, execute resize LAST,
and retain the original initial-page and wide toolbar assertions.
Do not mask a genuine reader defect or change rendering/persistence
based only on the contaminated test window.
