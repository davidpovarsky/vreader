# Readr interface visual review — 2026-11-29

**DRAFT — final15 Library/Settings traits, iPad and four-format review are still pending.**

The current final-source gallery selection contains **nine visually accepted
frames** from two completed passing iPhone cases in
`completion-20261129-15`: the EPUB reader and its retained tools, and the
explicitly selected Dark-theme chat. The source is
`666ee77be0bace35842e2fb3e0b9e62f3d4eefde`.
A tenth reviewed frame shows Search beneath the iOS first-use keyboard tutorial
and is excluded from the gallery pending a clean capture. Two additional
reader-restoration captures are byte-identical to the initial reader frame and
remain supporting execution evidence without duplicate gallery entries.

The earlier evidence confirms the AX5 profile-card, scaled sort-label and
single AI-settings disclosure corrections. It also exposed the compact
empty-chat issue documented below. **The corrected empty guidance is visible
in the fresh passing final15 Dark-chat capture.** The delivery manifest
`accepted-screenshots.json` now selects only the nine reviewed final15 frames;
its `reviewStatus` remains exactly `partial` until the remaining UI/format
outcomes and representative frames are established.

The final15 captures are genuinely new outputs of their successful cases.
Where their exact bytes match a previously inspected original, the verified
payload and pixel review are reused with explicit new-capture provenance.
Earlier failing or diagnostic captures are not relabeled as accepted evidence.
This is a visual evidence record, not an overall build or functional acceptance
claim. See [VALIDATION.md](VALIDATION.md) for execution results and
[PRESERVATION_MATRIX.md](PRESERVATION_MATRIX.md) for capability preservation.

## Source and evidence provenance

- The current final15 application/test revision is
  [`666ee77be0bace35842e2fb3e0b9e62f3d4eefde`](https://github.com/davidpovarsky/vreader/commit/666ee77be0bace35842e2fb3e0b9e62f3d4eefde).
  Its application-fix parent is
  `0b10515f7c201c3f83043b734ca7acb0da5487df`. The integration owner reports
  one application delta from e9cd2441: hiding the existing reader-content
  accessibility subtree while its More modal is active. This changes
  accessibility exposure, not reader rendering or action callbacks. The
  recorded application digest is
  `62566b26c1a1afae9b5412c5101a1b8aa4fdaffee2ac0a2f79e16accedd6cbe0`.
- The Mac validation owner subsequently confirmed **all eight final15 iPhone
  cases passed**, with zero failed or skipped cases across their groups.
  The remaining standard, Hebrew and AX5 artifact batches are exported but
  still await this independent visual review. iPad and four-format results
  are not inferred from the phone pass.
- The fresh `completion-20261129-15/iphone-epub-final` case
  `ReadrInterfaceSmokeTests/testEPUBReaderRetainsAllChromeAndSheetRoutes`
  **passed 1/1, with no failed or skipped cases**, as reported by the Mac
  validation owner. Its nine newly exported XCUIScreen attachments include
  the reader, Contents, Annotations, Display, Search, More, Book details and
  both reader-restoration states. The case exercised the exact More Book
  details action and destination plus dismissal/restoration paths. The
  initial and two restored-reader captures have identical bytes. Six
  distinct EPUB/tool frames are accepted; Search is excluded from the gallery
  because a native first-use keyboard tutorial covers its lower half.
- The fresh `completion-20261129-15/iphone-chat-final` case
  `ReadrInterfaceSmokeTests/testChatPresentationWithExistingDebugProvider`
  **passed 1/1** on the same final15 source and runtime. It explicitly selected
  the existing Dark reader theme and used the deterministic DEBUG mock
  provider. All three frames are accepted: Dark selection, complete compact
  empty guidance and mock reply. Their new-capture hashes match earlier
  reviewed pixels; the Dark-selection frame was also opened again through
  native media review. This does not claim live AI service functionality.
- Historical source
  [`e9cd2441fe5f3e83563b05e2674c794e0a943894`](https://github.com/davidpovarsky/vreader/commit/e9cd2441fe5f3e83563b05e2674c794e0a943894)
  contains both cache-write corrections. Its `cold-epub-final-20261129-11`
  first-open verification succeeded with absent cache, no retry and no forced
  root color scheme. The newly captured PNG matched the inspected 71af273d
  intermediate frame exactly. It remains prior-source cold-open evidence,
  separate from the current final15 gallery.
- Historical `completion09` ended with one pass and one failure: its Dark-chat
  case passed in 62.401 seconds, while EPUB stopped at an incorrect
  `Other` query for a native `Alert` container, before More-row/action
  acceptance. Test-only
  [`21f38336b23242ecaec17ede7e5e01ad286fd696`](https://github.com/davidpovarsky/vreader/commit/21f38336b23242ecaec17ede7e5e01ad286fd696)
  corrected the container query without changing e9cd2441 application bytes.
  The continuation `completion12` then reached the correct container and
  failed the first-row hittability assertion. Its PNG is identical to the
  earlier unobscured More diagnostic; it is not accepted as an interaction
  result. Diagnostic `13b` subsequently opened Book details by the native
  action despite false hittability. After the scoped accessibility correction,
  diagnostic `14b` passed all six native hit targets, Book details, both
  dismissal paths and reader restoration. These controlled diagnostics are
  recorded separately; the fresh passing final15 case above supplies the
  current-source acceptance evidence.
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
  revision. Its later runtime verification and subsequent accessibility corrections
  are distinguished in the final15 provenance above.
- The later More-menu diagnostic uses published revision
  [`3715796e211c308347217b338aa215c025073516`](https://github.com/davidpovarsky/vreader/commit/3715796e211c308347217b338aa215c025073516),
  run `completion-20261129-04`. The Mac validation owner confirms that this
  build includes the ff5dcc containment change. The screenshot was inspected
  after the test failed its strict row-hittability assertion; it is not a
  passing interaction result.
- A later verification target was published revision
  [`e6662670505f0a5ba43b86d6240740989d12b3b5`](https://github.com/davidpovarsky/vreader/commit/e6662670505f0a5ba43b86d6240740989d12b3b5),
  run `completion-20261129-05`. The integration owner reports that its app
  source is unchanged from
  [`2e51c4626a7fb24d61cf80325c0f6b277bd0b874`](https://github.com/davidpovarsky/vreader/commit/2e51c4626a7fb24d61cf80325c0f6b277bd0b874):
  it includes the compact empty-chat layout and More-menu modal/escape
  accessibility semantics. The test explicitly selects the existing Dark
  reader theme and now requires the exact More Book details identifier tap
  followed by the actual `scrollViews["bookDetailsSheet"]` destination. Two
  Dark-theme diagnostic captures from this run have been reviewed. Final
  accepted actual-Dark/More/compact-chat views were still pending at that
  stage. The later e9cd2441 chat captures supply actual Dark/compact-chat
  proof; earlier Paper screenshots are not relabeled as Dark evidence.
- A subsequent EPUB-load diagnostic uses published
  `70da23bc5fc53ca133fde5fcf997c4fde9767fb2`, reported by the Mac owner as the
  same application source as 2e51c462, on a fresh iPhone 17 Pro / iOS 27.2
  simulator. Its reviewed error state and successful same-file reopen are
  recorded separately under `epub-load-diagnostic-20261129-07`; they remain
  diagnostic evidence.
- Intermediate cold-open verification uses the separate application revision
  [`71af273d15c761412a9cd964e92e989674256917`](https://github.com/davidpovarsky/vreader/commit/71af273d15c761412a9cd964e92e989674256917),
  run `cold-epub-fixed-20261129-09`. Its mini-EPUB fixture was opened with a
  verified absent cache, no retry, system Dark appearance and a Paper reader
  theme, without the DEBUG root `--force-dark` override. The completed frame
  was reviewed successfully. At that point full acceptance was held for the
  separately identified bulk-cache writer correction; prior application-equivalence
  statements do not extend to this cache-fix revision.
- The build uses the repository's recorded eight CI compiler-compatibility
  patch groups. Build provenance and the retained patch diff belong to the
  validation record; this document does not treat an unbuilt source inspection
  as runtime evidence.
- Design reference: [DESIGN_CATALOG.md](DESIGN_CATALOG.md), based on Readr
  `acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef` and the documented VReader
  accessibility adaptations.
- The XCTest group screenshots use `XCUIScreen.main.screenshot()` and were
  exported from xcresult. The 07 diagnostic/reopen, 09 intermediate cold-open
  and 11 final cold-open images are
  full-screen `xcrun simctl io <owned-UDID> screenshot` captures, as confirmed
  by the Mac validation owner. Only named, completed, fixture-generated
  original PNGs were copied. Each delivered file's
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
| Same device/runtime, later e6662670 run | Standard text, actual Dark reader theme selected through Display, portrait | Selected Dark sheet and the later hidden-chrome failure state; chat not reached |
| Fresh iPhone 17 Pro simulator, iOS 27.2 (24B8117), 70da23bc diagnostic | Portrait; paper reader chrome | EPUB error state followed by readable content after same-file reopen |
| iPhone 17 Pro simulator, iOS 27.2 (24B8117), 71af273d intermediate | Portrait; system Dark, Paper reader theme; no forced root scheme; absent cache before first open | Readable cold EPUB render, full chrome and dark status-bar text on the light header |
| iPhone 17 Pro simulator, iOS 27.2 (24B8117), historical e9cd2441 | Portrait; system Dark, Paper reader theme; default text size/no override (category not separately measured); no forced root scheme; absent cache before first open, no retry | Historical cold render; exact bytes match the inspected intermediate frame |
| Same device/runtime, historical e9cd2441 chat case | Portrait; normal system Large text; en_US; dark test appearance override and explicitly selected Dark reader theme | Display selection; corrected compact empty chat; deterministic mock answer with keyboard |
| iPhone 17 Pro simulator, iOS 27.2 (24B8117), final15 666ee77b | Portrait; English; real system Large text; Light/Paper | Passing reader/tool case: EPUB, Contents, Annotations, Display, More and Book details; Search separately reviewed with native keyboard-onboarding overlay |
| Same final15 device/runtime/source | Portrait; English; real system Large text; explicitly selected Dark reader theme | Passing Dark selection, compact empty chat and deterministic mock reply |

The Hebrew-locale captures establish **RTL layout and enlarged-text behavior**.
Retained English labels appear where the application has no Hebrew translation.
These frames do not establish complete Hebrew localization, Hebrew document
typesetting or OCR recognition.

### Orientation metadata

The reviewed iPhone PNGs store a 1206 × 2622 raster. Earlier portrait files
use EXIF Orientation 1; the final15 portrait frames were verified at those
stored dimensions and viewed in the same displayed orientation.
The two landscape files use EXIF Orientation 8 and display as **2622 × 1206** in
an orientation-aware viewer. Their original metadata and bytes are retained.
The full landscape composition was inspected; these are not the earlier
invalid, shifted application-crop captures.

## Original PNG inventory

Each distinct PNG byte payload in this inventory was opened and visually
inspected after the staged file's SHA-256 matched the supplied Mac hash.
The final15 review used native media output from the verified task-specific
Windows staging folder while the scratch executor was unavailable. A later
capture with identical bytes reuses that pixel review and records its own
source/run provenance explicitly. Dimensions below describe the displayed
orientation; the stored-raster distinction is explained above.

### Current final15 reader and Dark chat — 666ee77b

All ten distinct payloads below are frozen originals from the two completed
passing cases. They store and display 1206 × 2622 portrait pixels. The
original paths are under `completion-20261129-15/iphone-epub-final/screenshots/`
for the six accepted reader/tool frames and excluded Search, and
`completion-20261129-15/iphone-chat-final/screenshots/` for the three Dark-chat
frames. Each staged filename has the exact supplied Mac byte count and SHA-256.

| Delivery filename | Original attachment | Bytes | SHA-256 | Review |
| --- | --- | ---: | --- | --- |
| `iphone-final15-reader-book-details.png` | `C8195F9F-8A85-4291-9FF2-0DF6A4732514.png` | 322825 | `d2c2e53ce30a778df98b305f31f2bf6763b2bf9793b8a9c7a987c28ccdc9b01d` | Accepted |
| `iphone-final15-reader-more-menu.png` | `EE151CFF-FD87-4931-9E33-9BA54DA96A87.png` | 754956 | `12f44585b1f302f26054a3597a31b14606bc932854647fb41070e93ed2f9f8f9` | Accepted |
| `iphone-final15-reader-search.png` | `00515C02-F583-457C-B6C3-0836D7441DEC.png` | 783972 | `167ea3bd011de54ea58ddec2f88e35e27068dff773f5c0cacbfc67672ac55a14` | Excluded: system keyboard tutorial |
| `iphone-final15-reader-display.png` | `AC0D9439-AE37-43EA-A933-F2E3D80DBC61.png` | 359007 | `4666094ea5b60b4b756de7d1d3c35560e80d33d5bdec800221ed22cfdf6478de` | Accepted |
| `iphone-final15-reader-annotations.png` | `49277F83-F932-4DA8-B886-F74E3F0CD712.png` | 323137 | `61c26fabfad6143d93833d2e5829d0902a1e2cfb2c0ac70f80c6644a7cc3a39e` | Accepted |
| `iphone-final15-reader-contents.png` | `10C11303-8040-45FB-82C4-5C53403A0BA1.png` | 278867 | `ae25d873352089322694ff449767e9585b3f682b3c25aff2469db1ce53d381e2` | Accepted |
| `iphone-final15-reader-epub.png` | `3B19EF68-84E6-4A7A-8212-E2E86C8D3C03.png` | 283817 | `cc19ccefd1788351c462526d5a236fdcef08d701df27fa4fc82daa074792a782` | Accepted |
| `iphone-final15-reader-ai-chat-answer-mock.png` | `A8ADFA82-DD9A-46F5-9A9D-D949DB5ED770.png` | 251015 | `503a1b5d782bebda0555252780476db5452f81d057289011374e4f8c9a956993` | Accepted |
| `iphone-final15-reader-ai-chat-empty-compact-dark.png` | `CA74BAD8-E4BC-4115-963A-CD143CB98DAA.png` | 316632 | `360022e65fb2bc5f2a5572a9f3d1767b47717894ebeaae42f9b2b6c866fbc2b1` | Accepted |
| `iphone-final15-reader-dark-theme-selected.png` | `72C86B47-02A9-4B53-AF43-900A8F0B6DD6.png` | 331477 | `47febd0419f30a3bc5fbfbe59b807d35053a69318eb4c3f0bf72cd1971469e5e` | Accepted |

The initial EPUB reader and two additional fresh restoration captures —
`DB2860FD-BEDD-4F69-B1C6-08AD6D05B2C5.png` after Book details and
`5018CCFF-0D14-4C90-862B-5779E52E2BAF.png` after More backdrop dismissal —
all have 283817 bytes and SHA-256
`cc19ccefd1788351c462526d5a236fdcef08d701df27fa4fc82daa074792a782`.
The restoration frames remain supporting case evidence without redundant
gallery entries.

Book details, Contents and the Search payload are newly distinct and were
opened directly for this review. The Dark-selection frame was also reopened.
EPUB, Annotations, Display, More and both chat-message states match already
inspected original bytes. The Mac owner certified genuinely new final15
attachments; their payload reuse is explicit in the delivery manifest.
In particular, the new More frame may match the earlier failure PNG visually
while its **new source and successful interaction case** are independently
recorded. The old diagnostic itself remains excluded.

### Historical cold-open capture — e9cd2441

The new original is
`cold-epub-final-20261129-11/reader-paper-system-dark-cold.png`, captured with
full-screen simctl on a new owned simulator. Its freshly reported hash is
identical to the previously inspected 71af273d image. The delivery uses the
distinct filename below and transparently recorded the identical-byte reuse
in the earlier partial manifest. The current final15 selection supersedes
that prior-source entry. Stored/display dimensions are
1206 × 2622, Orientation 1.

| Final delivery filename | Bytes | SHA-256 |
| --- | ---: | --- |
| `iphone-final-cold-epub-paper-system-dark-11.png` | 314188 | `67c4da902401e9de5a356436318b158b4019d8752d7d4db7aff60cbb74e40418` |

### Historical passing Dark-chat case — e9cd2441

Original attachments are under
`completion-20261129-09/iphone-rerun/screenshots/`. All three are untouched
XCUIScreen PNGs, 1206 × 2622 stored/display dimensions with Orientation 1.
They belong to the completed passing chat case, not the failed More query.

| Final delivery filename | Original attachment | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `iphone-final09-reader-dark-theme-selected.png` | `B7D602B1-7C83-40F2-A557-D77E1C1E9CDE.png` | 331453 | `3872c2a2cb31c4097ac626671ed652f3077dba71aa13f8706ca37e32cd9e898d` |
| `iphone-final09-reader-ai-chat-empty-compact-dark.png` | `B2DBBB79-90DA-4146-B056-04E03D538A30.png` | 316632 | `360022e65fb2bc5f2a5572a9f3d1767b47717894ebeaae42f9b2b6c866fbc2b1` |
| `iphone-final09-reader-ai-chat-answer-mock-dark.png` | `A4F24F17-4C74-42BD-811F-6C0E80237151.png` | 251015 | `503a1b5d782bebda0555252780476db5452f81d057289011374e4f8c9a956993` |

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

### More-menu continuation diagnostic — 21f38336

The completed `completion-20261129-12` failure attachment
`iphone-epub-corrected/screenshots/C77682C8-4ADC-4F6A-9DA1-C2A62CA41067.png`
has 754956 bytes and SHA-256
`12f44585b1f302f26054a3597a31b14606bc932854647fb41070e93ed2f9f8f9`.
It is byte-identical to the already inspected 3715796e diagnostic, so no
redundant transfer was needed. Source21f38336 retained e9cd2441 app bytes.
The row geometry is unobscured, but this case failed native hittability and
remains outside the accepted gallery.

### Dark-theme diagnostics — e6662670

Both original attachments come from
`completion-20261129-05/iphone-rerun/screenshots/`, store/display a
1206 × 2622 raster with Orientation 1, and remain diagnostic evidence outside
the accepted gallery. The descriptive delivery filenames preserve every byte.

| Original attachment | Delivery filename | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `F1D4048A-09C0-4F03-ABA2-3BC95A6323B0.png` | `iphone-dark-selected-05-diagnostic.png` | 331477 | `47febd0419f30a3bc5fbfbe59b807d35053a69318eb4c3f0bf72cd1971469e5e` |
| `FB611EA7-1A75-45C3-9E3A-5C08D35BE7BC.png` | `iphone-dark-after-failure-05-diagnostic.png` | 252289 | `19566fcd9127f55a99990764a694675ed330e0c65546fa227c56ac8dc8b1cfe1` |

### EPUB-load diagnostic — 70da23bc

The original `epub-load-diagnostic-20261129-07/reader-diagnostic.png` is
delivered as `iphone-epub-load-07-diagnostic.png`, with unchanged bytes,
1206 × 2622 stored/display dimensions and Orientation 1. It is excluded from
the accepted gallery.

| Bytes | SHA-256 |
| ---: | --- |
| 100972 | `c07eb2496060caa4e681f05ffad84eae07ec448569b7e4d515319ee4c80698f6` |

The subsequent original `same-file-reopen/reader-reopen.png` from that same
diagnostic run is delivered as `iphone-epub-reopen-07-diagnostic.png`.
Stored/display dimensions are 1206 × 2622, Orientation 1. It confirms the
observed recovery and remains outside the accepted gallery.

| Bytes | SHA-256 |
| ---: | --- |
| 314677 | `2a98c66e21a60b57b31c2b7a10f4f08437c7e634d49d26ba372dab93c3432c4a` |

### Cold-open intermediate proof — 71af273d

The original
`cold-epub-fixed-20261129-09/reader-paper-system-dark-cold.png` is delivered
as `iphone-cold-epub-paper-system-dark-09.png`, with unchanged bytes,
1206 × 2622 stored/display dimensions and Orientation 1. This is successful
source-scoped evidence, held separately from the final accepted gallery while
later source runs are verified. The historical 71af273d image itself remains
outside the accepted gallery; the e9cd2441 cold11 capture supplies separate
new-capture provenance for those identical visible pixels. Both are retained
as prior-source evidence relative to the current final15 gallery.

| Bytes | SHA-256 |
| ---: | --- |
| 314188 | `67c4da902401e9de5a356436318b158b4019d8752d7d4db7aff60cbb74e40418` |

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

### Reader More menu and Book details

The menu shows all six rows completely: Read aloud, Auto-turn pages,
Bilingual mode, Book details, Share book and Export annotations. The first
row's icon, title, subtitle and disclosure are fully inside the popover and
unobscured. The popover sits below the top toolbar. There is no visible
clipping or overlapping control in these pixels.

The older completion04 and completion12 screenshots had the same visible
geometry while their strict accessibility hittability assertion failed.
Diagnostic13b confirmed a native Book details action despite false hittability.
Diagnostic14b passed after the scoped reader-content accessibility correction.
The **fresh final15 case now passed the exact More action/destination and
dismissal/restoration assertions**. This separates visible layout from the
subsequently corrected accessibility semantics; identical pixels alone never
established successful interaction.

The fresh Book details sheet shows a full serif book title, author, editable
cover and Share action, followed by the readable metadata group and reading
totals. The compact cover's decorative title and opaque fingerprint/location
values are intentionally ellipsized; the main book title remains complete.
Lower reading-time content continues through the scroll viewport without
colliding with the metadata group. The test separately verifies its native
destination and return path. The capture does not prove every More option's
end-to-end behavior.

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
the earlier captured frame is the search entry state, not a result-list proof.

The final15 Contents sheet shows the complete serif book title and Done,
Contents/Bookmarks tabs with their counters, a chapter filter and both numbered
chapter titles. These controls do not overlap at the recorded normal Large
text size. The final15 Search entry shows its complete explanatory text, but
the system's first-use slide-to-type tutorial overlays the lower half.
That Search image is excluded from the accepted gallery; a clean supplemental
capture is requested. No application layout change is indicated by that
system overlay.

### Actual Dark selection and hidden-chrome diagnostic

The later selected-theme frame visibly confirms **Dark** through its selected
border in Display. The sheet adopts the warm dark surface and light ink;
Done, all five themes, Custom Background and Scroll/Paged remain legible. The
reader's top chrome is visible behind the sheet with expected modal dimming.

The after-failure frame shows an intact immersive document with **both reader
chrome bars and the status bar hidden**. There is no partially clipped toolbar
or displaced AI button. This establishes a hidden-chrome state at capture
time; the image alone does not prove which action caused it. The Mac owner
reported a failure waiting for `readerAIButton`, and the integration owner is
investigating whether the test's center tap hid chrome after a transient
accessibility miss. The chat sheet was never reached in this case, so these
frames do not verify the compact empty-chat correction or Dark chat styling.

### EPUB-load error diagnostic

The later diagnostic visibly displays **“The book could not be read.”**
beneath an outlined warning triangle on a black content area. The warm-paper
top chrome still shows Back, the fixture title, Search, Bookmark and More;
there is no document text, loading spinner or bottom reader bar. This is a
rendered error state, not a blank capture or proof that the document loaded.
The image does not establish the underlying cause.

The later same-file reopen screenshot visibly contains Chapter One with
three readable paragraphs, drop-cap/italic/strong styling, and the Chapter Two
heading and paragraph. Top and bottom reader chrome and the progress control
are present; the error triangle/message are absent. This independently
confirms rendered document content after reopening. The Mac owner reports
that the imported archive bytes and nanosecond modification time were
unchanged, with no reseed, reset, harness cache write or source change. Those
execution facts are separate from what the image proves; one successful
reopen does not establish reliable first-open behavior.

Both diagnostic frames also show white status-bar text on the light paper
header, with low visual contrast. The document and reader-control labels in
the reopen frame remain readable. This observed system-status appearance
detail was reported to the integration owner without changing app code.
Functional diagnosis belongs in the validation record, and both frames
remain excluded from the accepted gallery.

### First cold-open render and unforced Paper status bar

The 71af273d cold-open frame visibly shows readable Chapter One paragraphs,
drop-cap/italic/strong styling, Chapter Two content, the complete top toolbar,
progress control and all four bottom actions. No error or loading state is
visible. The Mac owner separately records that the cache was absent
immediately before this first open, no retry occurred, settle had no error
and the driver exited successfully. The PNG confirms actual rendering within
that execution context; it does not replace the pending full acceptance run.

The time and Wi-Fi status are now **black on the light Paper header**, with
clear visual contrast, while the operating system remains in Dark
appearance. No `--force-dark` root override was supplied. This distinguishes
the earlier low-contrast diagnostic from ordinary theme-driven appearance:
the earlier diagnostic retained that DEBUG-only root override, whereas the
reader requests `.light` for Paper. Read-only comparison also found
`VReaderApp.swift`, `ReaderContainerView.swift` and
`ReaderThemeV2+ColorScheme.swift` byte-identical to the original baseline;
Release does not apply `TestLaunchModifier`. No production status-bar change
was made to obtain this successful frame.

The later **e9cd2441 cold11** capture is byte-identical, so these
readability, chrome and status-bar findings also apply to its inspected
pixels. The Mac owner independently confirms a new first-open capture with
absent cache, no retry and no root override on that source. This cold
frame remains successful prior-source evidence, outside the current final15
gallery selection. It does not stand in for complete iPhone/iPad UI and
format results.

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

### AI conversation, compact-layout correction and final verification

The earlier completed deterministic mock conversation uses the catalog's paper/canvas
separation, iris AI marks and restrained tinted question bubble. Provider,
Summarize/Translate/Chat, Done, session title/New, Context, Sources and composer
remain visible. In the answer frame, the keyboard is shown and the composer
stays above it. The reply explicitly contains **[MOCK]**; this is evidence of
the existing DEBUG provider's presentation path only, not a live AI service.
The reply continues through the message scroll viewport. A light paper reader
sheet with a dark system keyboard preserves the independently selected reader
theme and is not interpreted as loss of dark-mode support.

The earlier empty-chat frame at the medium sheet detent exposed an issue: its
decorative bubble glyph is partly clipped at the bottom of the message
viewport, and the introductory sentence is below the visible area. The
source's fixed 60-point spacer precedes a 40-point scaled glyph in
`AIChatView.emptyStateView`; with the existing panel and session headers this
consumed the available compact height. The surrounding controls were visible,
and the subsequent mock conversation passed. With the
integration owner's scoped authorization, the correction now uses a compact
horizontal row with a fixed 24-point decorative glyph, the original headline
text/color semantics, vertical text wrapping and modest padding. It removes
the 60-point spacer and retains `chatEmptyState`; no state, callback, message,
composer or engine logic changed.

**The passing e9cd2441 medium-detent Dark capture verified this correction,
and the fresh successful final15 capture has identical inspected bytes.**
The complete “Ask questions about this book” guidance and its decorative
bubble glyph fit inside the visible message viewport, with no clipped icon or
hidden introductory text. Provider, Summarize/Translate/Chat, Done, the
conversation/New controls, Context, Sources and composer remain distinct and
visible. The actual Dark selection is shown in Display with all five reader
themes retained. The mock-answer frame has legible light ink, iris accents,
the explicit **[MOCK]** reply and composer above the native keyboard; the
longer reply continues through its scrolling viewport. No new presentation
defect was observed in these three frames, now accepted with their fresh
final15 source/run provenance. This is visual and
completed-case evidence, not a claim of live provider functionality.

## Pending review and limits

- Fresh final15 iPad, remaining Library/Settings traits and independent
  dark-list captures are pending visual review. The final15 More/Book details
  and compact Dark-chat cases passed and their representative frames are
  reviewed. The selected gallery currently contains nine final15 frames.
  Earlier diagnostic screenshots are not silently substituted for this source.
- A clean Search entry capture is pending because final15's initial Search
  attachment includes native keyboard onboarding. That image is reviewed but
  excluded from the gallery; it is not classified as an app rendering failure.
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
