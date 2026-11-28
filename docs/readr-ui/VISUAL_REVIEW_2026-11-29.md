# Readr interface visual review — 2026-11-29

**DRAFT — final More-menu, iPad, format and compact empty-chat verification is
still pending.**

Sixteen original screenshots from the corrected application have been
downloaded, hash-verified and visually reviewed. The previously identified AX5
profile-card fragmentation, unscaled sort label and duplicate AI-settings
disclosure are visibly corrected. The later reader/chat set exposes one
compact-layout issue in the empty-chat view, recorded below; it does not affect
the visible conversation controls or the completed mock-answer path.
One additional original screenshot from a later failing More-menu test was
reviewed as diagnostic evidence, bringing the inspected inventory to seventeen.
This is a visual evidence record, not an overall build or functional acceptance
claim. See [VALIDATION.md](VALIDATION.md) for execution results and
[PRESERVATION_MATRIX.md](PRESERVATION_MATRIX.md) for capability preservation.

## Source and evidence provenance

- The initial ten reviewed screenshots use application source
  [`5dc4b8af1834e0e390da37f0024e3e15c1f6c607`](https://github.com/davidpovarsky/vreader/commit/5dc4b8af1834e0e390da37f0024e3e15c1f6c607).
- Screenshot run: `ui-diagnostic-20261128-02`, exported only after each owning
  test group completed. The reviewed group directories are `iphone-standard`,
  `iphone-hebrew` and `iphone-accessibility` under that run's `review/` directory.
- The six later reader/chat screenshots use
  [`bd600f7a67a9283c39d64d4dac46268b157d2199`](https://github.com/davidpovarsky/vreader/commit/bd600f7a67a9283c39d64d4dac46268b157d2199),
  run `completion-20261129-03`, group `review/iphone-final`. The Mac validation
  owner reports that all 1,054 application/resource files match the initial
  reviewed revision; the changes between **5dc4b8af and bd600f7a** are confined
  to tests and documentation.
- The later application revision
  `ff5dccabc193b573c829bf876d83175fd42030b3` changes two presentation files to
  correct More-menu/Bilingual accessibility-container identifier propagation.
  The preceding application-file equivalence claim does **not** extend to this
  revision. Its final runtime/capture verification is pending in this record.
- The later More-menu diagnostic uses published revision
  [`3715796e211c308347217b338aa215c025073516`](https://github.com/davidpovarsky/vreader/commit/3715796e211c308347217b338aa215c025073516),
  run `completion-20261129-04`. The Mac validation owner confirms that this
  build includes the ff5dcc containment change. The screenshot was inspected
  after the test failed its strict row-hittability assertion; it is not a
  passing interaction result.
- The current verification target is published revision
  [`e6662670505f0a5ba43b86d6240740989d12b3b5`](https://github.com/davidpovarsky/vreader/commit/e6662670505f0a5ba43b86d6240740989d12b3b5),
  run `completion-20261129-05`. The integration owner reports that its app
  source is unchanged from
  [`2e51c4626a7fb24d61cf80325c0f6b277bd0b874`](https://github.com/davidpovarsky/vreader/commit/2e51c4626a7fb24d61cf80325c0f6b277bd0b874):
  it includes the compact empty-chat layout and More-menu modal/escape
  accessibility semantics. The test explicitly selects the existing Dark
  reader theme and now requires the exact More Book details identifier tap
  followed by the actual `scrollViews["bookDetailsSheet"]` destination. New
  actual-Dark/More/compact-chat captures are pending; earlier Paper screenshots
  are not relabeled as Dark evidence.
- The build uses the repository's recorded eight CI compiler-compatibility
  patch groups. Build provenance and the retained patch diff belong to the
  validation record; this document does not treat an unbuilt source inspection
  as runtime evidence.
- Design reference: [DESIGN_CATALOG.md](DESIGN_CATALOG.md), based on Readr
  `acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef` and the documented VReader
  accessibility adaptations.
- Screenshots were captured by `XCUIScreen.main.screenshot()`. Only named,
  completed, fixture-generated PNG exports were copied. Each delivered file's
  byte count and SHA-256 match the Mac export. No image generation, repainting,
  cropping, compositing or re-encoding was used.
- Original PNGs are delivered in
  `readr-delivery-20261129/screenshots/`; they are not copied into this source
  document. No temporary download links are included here.

## Devices and traits actually reviewed

| Device/runtime | Traits | Evidence reviewed |
| --- | --- | --- |
| iPhone 17 Pro simulator, iOS 27.2 (24B8117) | Standard text, light appearance, portrait | Library grid; Settings overview; AI capabilities and semantic-model forms |
| Same device/runtime | Dark appearance, portrait | Native book context menu over the dark library |
| Same device/runtime | `AppleLanguages = he`, locale `he_IL`, real system extra-extra-extra-large (XXXL) | Library portrait; Library and Settings landscape |
| Same device/runtime | Real system accessibility-extra-extra-extra-large (AX5), light appearance, sync fixture enabled | Library toolbar/sort layout and Settings profile before scrolling |
| Same device/runtime, later bd600f7a run | Standard text, paper reader theme, portrait | Actual EPUB render; Display; Search with keyboard; Annotations; empty chat at medium detent; deterministic mock answer with keyboard |
| Same device/runtime, later 3715796e run, Xcode 27.0 | Standard text, paper reader theme, portrait | More-menu diagnostic from the failed strict-hittability case |

The Hebrew-locale captures establish **RTL layout and enlarged-text behavior**.
Retained English labels appear where the application has no Hebrew translation.
These frames do not establish complete Hebrew localization, Hebrew document
typesetting or OCR recognition.

### Orientation metadata

The iPhone PNGs store a 1206 × 2622 raster. Portrait files use EXIF Orientation 1.
The two landscape files use EXIF Orientation 8 and display as **2622 × 1206** in
an orientation-aware viewer. Their original metadata and bytes are retained.
The full landscape composition was inspected; these are not the earlier
invalid, shifted application-crop captures.

## Original PNG inventory

Every file in this table was opened and visually inspected after its local
SHA-256 matched the supplied Mac hash. Dimensions below describe the displayed
orientation; the stored-raster distinction is explained above.

### Initial corrected interface — 5dc4b8af

| Original filename | Display dimensions | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `iphone-library-light-grid.png` | 1206 × 2622 | 429130 | `721ee524a207f23bb8e0b4227ad1c64d18a1df4d3fc06e936a078db53074378e` |
| `iphone-library-book-context-menu.png` | 1206 × 2622 | 205487 | `f0a06ae7535910e6fd031991f5b721f5ff39c03a47f0f87f8b67cb056734853f` |
| `iphone-settings-overview.png` | 1206 × 2622 | 201435 | `27202e7acdce4f1ea49b81c40406a40e7c5578b1bfc31e90bc3293438e61748c` |
| `iphone-settings-ai-capabilities.png` | 1206 × 2622 | 243917 | `754777d268a612baa8b1be8b05f9b58b1107dda67d9124bfdf177818a009e248` |
| `iphone-settings-semantic-model.png` | 1206 × 2622 | 297555 | `fb474fb77b1d2410d4e9ed4daf63a172a6c53cc2d329c9fe17f42f0110327a0f` |
| `iphone-library-hebrew-large-type.png` | 1206 × 2622 | 427866 | `eab36b5a616de77f62fb0d6c8deb0f4db605d7001bd4dd4c9aebe6b55683a551` |
| `iphone-library-hebrew-landscape.png` | 2622 × 1206; EXIF 8 | 312972 | `4332076e744315ea26a77ba3e9a9d18de86e418e222bba20a2db70ad77e0221c` |
| `iphone-settings-hebrew-landscape.png` | 2622 × 1206; EXIF 8 | 145120 | `0ced76d236a6dd20b5446617bd58f4db6d1c49bbea3eb8d2c1af60bb902046c9` |
| `iphone-library-accessibility-type-ax5-with-sync.png` | 1206 × 2622 | 297802 | `37dc5f200ecc755cee12b5715b0429966ef545822946b66108c82367a07f164a` |
| `iphone-settings-accessibility-type-ax5-profile.png` | 1206 × 2622 | 219604 | `54f9f6e2b231a4418d8c3872bf052cdf80c59de50f1891192527a0f4b106c299` |

### Fresh reader/chat captures — bd600f7a

All six files below store a 1206 × 2622 raster with EXIF Orientation 1. The
EPUB and Annotations exports were freshly captured in this run and happen to
be byte-identical to their earlier Mac captures. They are not renamed copies
of the earlier unsuccessful transfer requests.

| Original filename | Display dimensions | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `iphone-final-reader-ai-chat-answer-mock.png` | 1206 × 2622 | 248473 | `e6aa282944ad4573ac128ec5aea31e2bd6004dd0a047192924077143c4f4a255` |
| `iphone-final-reader-ai-chat-empty.png` | 1206 × 2622 | 310750 | `cb92041e03ca1495258ca0296c7f7913357d5fd73dd0599e39d7263d0ee96b74` |
| `iphone-final-reader-display.png` | 1206 × 2622 | 359007 | `4666094ea5b60b4b756de7d1d3c35560e80d33d5bdec800221ed22cfdf6478de` |
| `iphone-final-reader-search.png` | 1206 × 2622 | 178907 | `4677329f6a362851345043aa436d4ff80c3d30cff249542272b735dcc304efa5` |
| `iphone-final-reader-epub.png` | 1206 × 2622 | 283817 | `cc19ccefd1788351c462526d5a236fdcef08d701df27fa4fc82daa074792a782` |
| `iphone-final-reader-annotations.png` | 1206 × 2622 | 323137 | `61c26fabfad6143d93833d2e5829d0902a1e2cfb2c0ac70f80c6644a7cc3a39e` |

### More-menu diagnostic — 3715796e

This exact original attachment is retained as
`iphone-more-04-diagnostic-failure.png` in the delivery folder. The descriptive
filename changes no bytes. Stored/display dimensions are 1206 × 2622.

| Original run-relative filename | Bytes | SHA-256 |
| --- | ---: | --- |
| `iphone-epub-final/screenshots/6F5FC1F1-2CD3-4CE1-9815-37CBFD1AEC21.png` | 754956 | `12f44585b1f302f26054a3597a31b14606bc932854647fb41070e93ed2f9f8f9` |

## Findings against the catalog

### Library and native book actions

The light grid shows the catalog's warm canvas, serif hierarchy, neutral
toolbar, restrained iris AI mark and visually dominant covers. Two cover
columns align correctly in portrait. Captions and authors occupy their
reserved positions; the intentionally long fixture title truncates without
crossing into the neighboring card. The normal-size sort label remains
readable after conversion to the scaled font modifier.

The dark context menu clearly displays all five existing actions: Info, Share,
Set Cover, Add to Collection and Delete. Delete retains destructive signaling.
The dimmed library behind the open native menu is expected modal treatment;
its dimmed colors are not used as evidence for normal dark-list contrast.
The independent dark-list screenshot has not yet been reviewed in this final
set.

### Reader More-menu diagnostic

The later diagnostic frame shows all six rows completely: Read aloud,
Auto-turn pages, Bilingual mode, Book details, Share book and Export
annotations. The first row's icon, title, subtitle and disclosure are fully
inside the popover and unobscured. The popover sits below the top toolbar; no
visible sheet or overlapping control covers the first row. This rules out
visible clipping in this frame, but it does not establish tappability. The
owning test failed its strict first-row hittability check, and the integration
owner is resolving the accessibility/hit-testing behavior. Functional
acceptance remains open until the corresponding real interaction passes.
In a separate baseline diagnostic, the integration owner reports that a
physical coordinate tap **did open Book details**; an initial destination
query used the wrong element type (`Other` rather than the actual scroll
view). This corrects the diagnostic interpretation, but does not resolve the
reported nonhittable accessibility elements. The next test uses the exact row
identifier and the correct destination type.

### Settings and AI configuration

The Settings overview uses paper chrome, warm canvas, white groups, subtle
separators, a serif profile heading and neutral glyphs. Done and Stats are
visible. **AI Agent & Capabilities now has exactly one visible disclosure
chevron**, confirming the targeted correction.

The AI capabilities and semantic-model screenshots retain clear native Back
navigation and the outer Done action. Visible switches, permissions, MCP
navigation, model status/download and backend controls remain readable.
Content continues through a native scrolling form without overlap. These are
configuration-route screenshots; they do not demonstrate OCR, a model
download, local inference, MCP execution or a cloud-provider request.

### Actual AX5 corrections

The Settings profile now displays **Your library in full**, reading totals
across two readable lines, and a distinct Stats button below. The previous
three-column squeeze that broke the heading into fragments is absent.
The fixed decorative library glyph remains contained in its tile. The
following WebDAV and Book Sources labels wrap at whole-word boundaries.

The Library's Title sort label visibly scales and occupies its own row below
the enlarged All books heading. Import, sync status, source heading and
toolbar controls remain separated; the shelf adapts to one column on this
phone. No visible overlap was found in the reviewed frame.

Done is fully visible in the enlarged Settings header. Separately, the Mac
validation owner reports that this group passed the **exact
`settingsDoneButton` identifier** and toolbar reachability assertions. That
functional result is distinguished from what can be established by a PNG.

### RTL and landscape

The Hebrew-locale portrait capture mirrors toolbar placement, source/title
alignment, the sort affordance, first-card order and caption/author alignment.
The landscape Library preserves all visible toolbar controls and uses four
cover columns with intact proportions. Settings mirrors Done, its profile
glyph/text/Stats arrangement and disclosure rows. The reviewed full frames
show no shifted application region, black capture band or clipped header
control.

### Reader, Display and Search

The actual EPUB fixture shows the serif toolbar title, neutral Back/Search/
Bookmark/More controls, thin separators, a warm paper document surface and a
stable bottom bar. Contents, Notes, Display and iris AI remain visible with
their labels. The rendered chapter headings, drop caps, emphasis and strong
markup remain legible inside the document; this confirms this fixture's
visible render, not every EPUB style or page.

Display shows all five existing themes — Paper, Sepia, Dark, OLED and Photo —
with a clear selected Paper border. The Custom Background switch and
Scroll/Paged control remain visible and differentiated. Additional form
content continues below the sheet's scroll viewport. The Search sheet keeps
its field, Cancel action and explanatory copy clear above the native keyboard;
the captured frame is the search entry state, not a result-list proof.

### Annotations and its preserved dismissal contract

Annotations supplies its existing Export action as a custom trailing slot.
The shared chrome intentionally suppresses its fallback Close action when
that slot is supplied. The preserved contract is Export plus native sheet
dismissal. The fresh image visibly shows Export and the native grabber, all
four tabs (All, Highlights, Notes, Bookmarks), counts, and the complete empty
state illustration/heading/instructions without overlap. The Mac validation
owner reported the exact `annotationsExportButton` and native Sheet Grabber in AX;
the earlier test assumption that every reader sheet exposes `sheetCloseButton`
was corrected in the test harness. No additional Close action is expected by
this preserved contract.

### AI conversation and one remaining compact-layout issue

The completed deterministic mock conversation uses the catalog's paper/canvas
separation, iris AI marks and restrained tinted question bubble. Provider,
Summarize/Translate/Chat, Done, session title/New, Context, Sources and composer
remain visible. In the answer frame, the keyboard is shown and the composer
stays above it. The reply explicitly contains **[MOCK]**; this is evidence of
the existing DEBUG provider's presentation path only, not a live AI service.
The reply continues through the message scroll viewport. A light paper reader
sheet with a dark system keyboard preserves the independently selected reader
theme and is not interpreted as loss of dark-mode support.

The empty-chat frame at the medium sheet detent exposes an issue: its
decorative bubble glyph is partly clipped at the bottom of the message
viewport, and the introductory sentence is below the visible area. The
source's fixed 60-point spacer precedes a 40-point scaled glyph in
`AIChatView.emptyStateView`; with the existing panel and session headers this
consumes the available compact height. The surrounding controls are visible,
and the subsequent mock conversation passed, but the empty state needs a
fresh screenshot after its compact presentation adjustment. With the
integration owner's scoped authorization, the correction now uses a compact
horizontal row with a fixed 24-point decorative glyph, the original headline
text/color semantics, vertical text wrapping and modest padding. It removes
the 60-point spacer and retains `chatEmptyState`; no state, callback, message,
composer or engine logic changed. The published implementation is awaiting
the relevant real medium-detent capture from the `e6662670` test run; this record
does not yet mark the issue visually verified.

## Pending review and limits

- Fresh final iPad, post-fix More-menu and independent dark-list captures are
  pending visual review, together with verification of the compact empty-chat
  correction. Earlier diagnostic screenshots are not silently substituted for
  the final source.
- Three initial standard-group download-link requests did not complete:
  dark list, EPUB and Annotations. Their original exception details were not
  retained, so the cause is unclassified. Those transfers were left untouched;
  no alternate encoding/chunk transport was used. The six new, independently
  completed reader/chat exports above were transferred successfully through
  their separately approved artifact links.
- Final TXT, Markdown, PDF and native Kindle-format screenshots will be listed
  only after they are delivered and inspected. Source preservation and earlier
  diagnostic passes do not by themselves establish final visual coverage.
- The completed chat test uses the existing deterministic DEBUG mock provider.
  Its frame proves only the chat presentation path, not a live provider,
  external MCP endpoint or local model.
- This review covers the listed simulator/runtime, traits and visible frames.
  It does not claim every screen size, every text-size/locale combination,
  physical-device behavior or a complete VoiceOver/keyboard interaction audit.
- Static screenshots cannot establish state persistence, end-to-end service
  behavior, every document page, network success or performance. Those claims
  require their corresponding execution evidence in the validation record.

The document remains DRAFT until the pending representative views are assessed
and the inventory and findings are updated to match the actual final evidence.
