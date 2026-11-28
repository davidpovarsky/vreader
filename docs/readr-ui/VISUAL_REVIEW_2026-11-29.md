# Readr interface visual review — 2026-11-29

**DRAFT — final reader, chat, iPad and format captures are still pending.**

Ten original screenshots from the corrected application have been downloaded,
hash-verified and visually reviewed. No new presentation defect was observed
in those frames. The previously identified AX5 profile-card fragmentation,
unscaled sort label and duplicate AI-settings disclosure are visibly corrected.
This is a visual evidence record, not an overall build or functional acceptance
claim. See [VALIDATION.md](VALIDATION.md) for execution results and
[PRESERVATION_MATRIX.md](PRESERVATION_MATRIX.md) for capability preservation.

## Source and evidence provenance

- Reviewed application source:
  [`5dc4b8af1834e0e390da37f0024e3e15c1f6c607`](https://github.com/davidpovarsky/vreader/commit/5dc4b8af1834e0e390da37f0024e3e15c1f6c607).
- Screenshot run: `ui-diagnostic-20261128-02`, exported only after each owning
  test group completed. The reviewed group directories are `iphone-standard`,
  `iphone-hebrew` and `iphone-accessibility` under that run's `review/` directory.
- The completion run uses
  `bd600f7a67a9283c39d64d4dac46268b157d2199`. The Mac validation owner reports
  that all 1,054 application/resource files match the reviewed revision;
  changes are confined to tests and documentation. Captures from that run will
  be identified separately when actually reviewed.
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

### Annotations contract — final image review pending

Annotations supplies its existing Export action as a custom trailing slot.
The shared chrome intentionally suppresses its fallback Close action when
that slot is supplied. The preserved contract is Export plus native sheet
dismissal, rather than an additional Close button. The Mac validation owner
reported the exact `annotationsExportButton` and native Sheet Grabber in AX;
the earlier test assumption that every reader sheet exposes `sheetCloseButton`
was corrected in the test harness. The final Annotations image has not yet
been opened by this visual reviewer, so this paragraph records the contract
and reported AX evidence, not visual acceptance of that screen.

## Pending review and limits

- Fresh final iPad, EPUB/reader tools, Annotations, dark-list and AI-conversation
  captures are pending visual review. Earlier diagnostic screenshots are not
  silently substituted for the final source.
- Three initial standard-group download-link requests did not complete:
  dark list, EPUB and Annotations. Their original exception details were not
  retained, so the cause is unclassified. Those transfers were left untouched;
  no alternate encoding/chunk transport was used. New completion-run evidence
  will be identified explicitly.
- Final TXT, Markdown, PDF and native Kindle-format screenshots will be listed
  only after they are delivered and inspected. Source preservation and earlier
  diagnostic passes do not by themselves establish final visual coverage.
- The planned chat test uses the existing deterministic DEBUG mock provider.
  Any resulting frame will prove only the chat presentation path, not a live
  provider, external MCP endpoint or local model.
- This review covers the listed simulator/runtime, traits and visible frames.
  It does not claim every screen size, every text-size/locale combination,
  physical-device behavior or a complete VoiceOver/keyboard interaction audit.
- Static screenshots cannot establish state persistence, end-to-end service
  behavior, every document page, network success or performance. Those claims
  require their corresponding execution evidence in the validation record.

The document remains DRAFT until the pending representative views are assessed
and the inventory and findings are updated to match the actual final evidence.
