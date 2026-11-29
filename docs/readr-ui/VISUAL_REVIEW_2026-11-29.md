# Readr interface visual review — 2026-11-29

**Visual review complete — 76 accepted original PNGs from the final20 source.**

The primary selection contains **76 accepted original PNGs**, all genuinely
captured by final20 at source
`b0e716dc214bda680f6053f7c312896ba7784250`:
28 iPhone interface originals, 28 iPad standard/trait originals,
16 stable native-window originals and four real-file format renders. All use corrected application tree
`578ad30e414e93834edef96cd359264df8455aa9`.

All **17 final20 interface cases and four real-file format cases** passed
with zero failures or skips: eight phone, eight iPad standard/trait, one
genuine native-window case, and TXT, Markdown, PDF and native Kindle.
No blocking visual defect was found in the selected states. Twenty-five
selected originals were directly inspected. For 51 captures, personal
pixel-level judgment was carried forward only after exact SHA-256/byte
equality and fresh source/run/capture provenance were verified. References
include previously reviewed historical originals, controlled19 originals,
and one directly reviewed same-case restored state. No old file was
relabeled.

The integration owner independently inspected priority phone, iPad,
Hebrew-landscape, window and native Kindle originals with the same conclusion. The
preserved running-divider overlay and RTL-versus-localization
qualifications below remain explicit.

The primary manifest is `reviewStatus: "complete"`. Every selected original
has completed visual review and exact file-integrity verification. Controlled19
originals remain separately preserved at source
`5417477156b00b5bf233416ffccd110c30bf8889`; none is selected for the
primary ZIP because fresh final20 equivalents are available.

Runtime execution, preservation findings and final engineering results are
recorded in [VALIDATION.md](VALIDATION.md),
[PRESERVATION_MATRIX.md](PRESERVATION_MATRIX.md) and
[FINAL_ACCEPTANCE_2026-11-29.json](FINAL_ACCEPTANCE_2026-11-29.json).
This report records original-image observations, exact provenance and
evidence limits; it does not substitute screenshots for those gates.

## Current source and completed visual evidence

| Item | Exact identity or result |
|---|---|
| Full capture/test source | `b0e716dc214bda680f6053f7c312896ba7784250` |
| Application correction commit | `2c0c1fa7b9cfa8f5be722decde680e4144838299` |
| Application tree, not a commit | `578ad30e414e93834edef96cd359264df8455aa9` |
| Normalized application Swift digest, 954 files | `ce0694bfa03307d782e249070ea6f749823638868475d4f801ee432280fa1eb4` |
| Run | `completion-20261129-20` |
| Completed interface cases | 17 passed, 0 failed, 0 skipped |
| Completed real-file format cases | 4 passed, 0 failed, 0 skipped |
| Selected original PNGs | 76; all captured at the full final20 source |
| Devices | iPhone 17 Pro and iPad Air 11-inch (M3) simulators, arm64 |
| Runtime/toolchain | iOS 27.2 (24B8117), Xcode 27.0 (27A266a) |
| Standard traits | English/en_US, actual system Large; Light/Paper and explicit Dark cases |
| Large-text traits | he_IL with actual system XXXL; English with actual system AX5 |
| Window traits | English/en_US, system Large, Light/Paper, landscapeLeft; genuine same-session resizing |
| Fixtures | Deterministic library metadata, bundled mini-EPUB, existing DEBUG mock AI, and real committed format fixtures |
| Original capture method | XCUIScreen screenshot attachments exported from completed xcresults |

No image was cropped, re-encoded, rotated on disk, generated or otherwise
altered. Landscape PNGs retain their original EXIF orientation; the offline
gallery uses relative original-PNG links and does not fetch remote assets.
Code filenames in this GitHub report identify gallery files; they are not
relative image links into the repository.

## Final20 iPhone review

The standard group passed **6/6**, the Hebrew/XXXL group **1/1**, and the
actual system AX5 group **1/1**, with no failed or skipped cases.
These fresh captures use an iPhone 17 Pro simulator, iOS 27.2 (24B8117),
and source `b0e716dc214bda680f6053f7c312896ba7784250`.
Standard English captures use system Large. The Hebrew group uses
`he_IL` and actual system extra-extra-extra-large; AX5 uses actual system
accessibility-extra-extra-extra-large.

### Findings

- **Reader and menus:** the directly reviewed ordinary EPUB and More
  originals show readable body/headings and top controls below the status
  band. All four bottom actions and all six More actions fit. Contents,
  Annotations, Display and Book details match their personally reviewed
  prior pixel payloads exactly. Annotations retains Export and native
  dismissal. The two later reader-restoration captures match the fresh
  initial EPUB original exactly and are preserved as redundant evidence.
- **Dark AI presentation:** the Display image visibly selects Dark.
  The compact medium-detent chat contains its full guidance and surrounding
  controls. The mock-answer capture keeps the composer above the keyboard
  and labels its deterministic reply `[MOCK]`. A long conversation remains
  scrollable; the image is not described as showing the full answer at once.
- **Search and import:** the newly inspected Reader Search frame has a
  complete search field, Cancel, guidance and keyboard, with no first-use
  iOS tutorial overlay. The newly inspected document picker shows its native
  Recents/Shared/Browse controls and No Recents state. The native picker
  keeps the platform's visual language.
- **Library and Settings:** the light grid, dark list, native book menu,
  search/source/collection/catalog routes and Settings surfaces have exact
  payload matches to personally reviewed historical originals. Their warm
  surfaces, serif hierarchy, bounded long-title treatment and retained
  actions are unchanged. AI settings retains its single disclosure chevron.
- **RTL and enlarged type:** the exact matching phone captures retain the
  reviewed mirrored RTL arrangement, actual XXXL text and full landscape
  geometry. Retained English labels are visible where no Hebrew localization
  exists. Actual AX5 keeps the complete profile/Stats/Done and separate
  toolbar/sort arrangement. These are layout observations, not full
  translation or Hebrew-book rendering coverage.

### Frozen phone metadata

| Artifact | Bytes | SHA-256 |
|---|---:|---|
| `artifacts/iphone-final20-standard-safe-artifacts.json` | 24,111 | `5104b288ab7913cda27e0002f642ee8838eedc984ed14f6ff1a94898ff8aa093` |
| `artifacts/iphone-final20-hebrew-safe-artifacts.json` | 3,910 | `89ceecfb8a3ac20ba6dec918b204df725305ae7e893e7b7daeeff11bc216e2d9` |
| `artifacts/iphone-final20-accessibility-safe-artifacts.json` | 4,062 | `6b2cabef2323600a9f85f7892c1f26622283e9790c708a8650565384ca2979ec` |

All 31 staged phone originals were independently verified for byte count,
SHA-256, PNG signature, stored dimensions and EXIF orientation. Twenty-eight
are selected; two identical reader-restoration captures and the duplicate
AX5 Settings image remain preserved outside the gallery.

Portrait phone images display at **1206 × 2622** pixels. The two landscape
originals retain the same stored dimensions with EXIF orientation 8 and
display at **2622 × 1206**. The manifest records each original's exact
dimensions and any prior-pixel review identity.

### Selected final20 phone originals

| Original delivery filename | Bytes | SHA-256 | Visual finding/caption |
|---|---:|---|---|
| `iphone-final20-reader-dark-theme-selected.png` | 331,477 | `47febd0419f30a3bc5fbfbe59b807d35053a69318eb4c3f0bf72cd1971469e5e` | Display with the actual Dark reader theme selected and all five themes retained. |
| `iphone-final20-reader-ai-chat-empty-compact-dark.png` | 316,632 | `360022e65fb2bc5f2a5572a9f3d1767b47717894ebeaae42f9b2b6c866fbc2b1` | Dark medium-detent chat with complete compact guidance and all surrounding controls. |
| `iphone-final20-reader-ai-chat-answer-mock.png` | 251,015 | `503a1b5d782bebda0555252780476db5452f81d057289011374e4f8c9a956993` | Dark chat with explicit deterministic MOCK reply and composer above the keyboard. |
| `iphone-final20-library-dark-list.png` | 126,619 | `c23bd3f49be7b90e3c4d025a8b087464ac8842644ce6b68b219585b30bba8326` | Dark Library list with readable book metadata and retained toolbar actions. |
| `iphone-final20-library-book-context-menu.png` | 205,487 | `f0a06ae7535910e6fd031991f5b721f5ff39c03a47f0f87f8b67cb056734853f` | Dark library with all five existing native book actions. |
| `iphone-final20-library-empty.png` | 151,370 | `648773f23b584a5e1023301e6df024b3529d255c0062e47c8399959b63cc1063` | Empty Library with full supported-format guidance and Import Books. |
| `iphone-final20-library-import-picker.png` | 131,177 | `9bac1215df1a438e2bbffe1c7d3fec0cc70493f9ebbee0652aa4b98902b5d746` | Preserved native document picker: Recents, Shared and Browse with the No Recents empty state. |
| `iphone-final20-reader-epub.png` | 283,817 | `cc19ccefd1788351c462526d5a236fdcef08d701df27fa4fc82daa074792a782` | Readable EPUB fixture with top toolbar, progress and all four bottom actions. |
| `iphone-final20-reader-contents.png` | 278,867 | `ae25d873352089322694ff449767e9585b3f682b3c25aff2469db1ce53d381e2` | Contents: chapter/bookmark tabs, chapter filter and both fixture chapters. |
| `iphone-final20-reader-annotations.png` | 323,137 | `61c26fabfad6143d93833d2e5829d0902a1e2cfb2c0ac70f80c6644a7cc3a39e` | Annotations: four tabs, preserved Export action and native sheet dismissal. |
| `iphone-final20-reader-display.png` | 359,007 | `4666094ea5b60b4b756de7d1d3c35560e80d33d5bdec800221ed22cfdf6478de` | Display: Paper, Sepia, Dark, OLED and Photo themes, background and reading-mode controls. |
| `iphone-final20-reader-search.png` | 178,907 | `4677329f6a362851345043aa436d4ff80c3d30cff249542272b735dcc304efa5` | Reader Search: full guidance, search field and Cancel above the keyboard, without an iOS tutorial overlay. |
| `iphone-final20-reader-more-menu.png` | 754,956 | `12f44585b1f302f26054a3597a31b14606bc932854647fb41070e93ed2f9f8f9` | More: six retained reader actions, followed by verified native Book details and dismissal paths. |
| `iphone-final20-reader-book-details.png` | 322,825 | `d2c2e53ce30a778df98b305f31f2bf6763b2bf9793b8a9c7a987c28ccdc9b01d` | Book details: serif hierarchy, editable cover, metadata and reading totals. |
| `iphone-final20-library-light-grid.png` | 429,130 | `721ee524a207f23bb8e0b4227ad1c64d18a1df4d3fc06e936a078db53074378e` | Light Library: warm paper canvas, serif titles and cover grid. |
| `iphone-final20-library-search.png` | 253,613 | `7e7c4c559ac9c01618ec76f2501eb78650b84657298ef294a434af2f7f4ee85d` | Library query entry and filtered shelf above the native keyboard. |
| `iphone-final20-library-reading-sources.png` | 537,569 | `f4ae83abac2f7067f3e417a1968bdcf182aabd6ad4c6e4414b17bfe1edf8fe43` | Reading source selector with Library, HebrewBooks and Manage Catalogs. |
| `iphone-final20-library-collections.png` | 110,680 | `d2f8e778d036644f60280f7b9ff72f1efd9a9bf8ca1558d7fed1bd5266d78768` | Collection filter with All Books, New Collection and Done. |
| `iphone-final20-library-opds.png` | 156,341 | `83ec568ad303d3ecc8825d4174a8e1ea877dbac092ed24682500da0e7ba6fe3f` | OPDS catalogs with the preserved add-catalog controls. |
| `iphone-final20-settings-overview.png` | 201,435 | `27202e7acdce4f1ea49b81c40406a40e7c5578b1bfc31e90bc3293438e61748c` | Settings overview with profile, Stats and the single AI disclosure. |
| `iphone-final20-settings-support.png` | 193,658 | `ce18161674c8d747d7c6858dfacfde436607b766ade44eb5ddb6236f88c02835` | Reading and support settings: replacement rules, HTTP TTS and diagnostics. |
| `iphone-final20-settings-ai-capabilities.png` | 243,917 | `754777d268a612baa8b1be8b05f9b58b1107dda67d9124bfdf177818a009e248` | AI capabilities, permissions and MCP configuration routes. |
| `iphone-final20-settings-semantic-model.png` | 297,555 | `fb474fb77b1d2410d4e9ed4daf63a172a6c53cc2d329c9fe17f42f0110327a0f` | Semantic-model settings and retained backend/model controls. |
| `iphone-final20-library-hebrew-large-type.png` | 427,866 | `eab36b5a616de77f62fb0d6c8deb0f4db605d7001bd4dd4c9aebe6b55683a551` | Hebrew-locale RTL Library with actual system XXXL text. |
| `iphone-final20-library-hebrew-landscape.png` | 312,972 | `4332076e744315ea26a77ba3e9a9d18de86e418e222bba20a2db70ad77e0221c` | Hebrew-locale Library in landscape with four cover columns. |
| `iphone-final20-settings-hebrew-landscape.png` | 145,120 | `0ced76d236a6dd20b5446617bd58f4db6d1c49bbea3eb8d2c1af60bb902046c9` | Hebrew-locale Settings in landscape with mirrored controls. |
| `iphone-final20-library-accessibility-type-ax5-with-sync.png` | 294,803 | `35a41c0f05e04c21a96de89bc79d1481c915f41795c4e6217d7eb2ec23ba7ccb` | Actual AX5 Library: separate controls, sync state and scaled sort row. |
| `iphone-final20-settings-accessibility-type-ax5-profile.png` | 218,267 | `7521d339a6dc78efc19041c4b8c7ed4e169b10985edbc4fe4cfed51d52c11a61` | Actual AX5 Settings: complete profile heading, totals, Stats and Done. |

## Final20 standard iPad review

The standard iPad group passed **6/6**, with zero failed or skipped cases,
on a fresh iPad Air 11-inch (M3), iOS 27.2 (24B8117), English/en_US,
actual system Large and portrait orientation. Per-case images distinguish
Light/Paper from explicitly selected Dark and deterministic mock chat.
The source is `b0e716dc214bda680f6053f7c312896ba7784250`.

All 25 originals passed independent size, SHA-256, PNG signature and
dimension/orientation checks. Twenty-three are selected: six directly
inspected new originals and 17 exact matches to previously personally
reviewed pixel payloads. The two identical restored-reader snapshots remain
preserved outside the gallery. All display at **1640 × 2360** pixels.

The fresh EPUB and More images are now accepted with an explicit
qualification: the small uppercase running Chapter One divider is partly
under the existing floating toolbar; the main heading/body and controls
remain readable. Focused19 supplies the same-application hidden/restored
companion and stable-position evidence. This does not retroactively relabel
or accept the old source666 held originals.

The directly reviewed Dark empty and answered chat frames retain clear
guidance, tabs, thread controls, source/context chips and a composer above
the keyboard. The response is explicitly `[MOCK]`. The native document
picker and scrolled Settings frames differ from history and were inspected
directly: their navigation/actions and displayed text remain readable.
The remaining Library, configuration, Search and reader-sheet selections
have exact verified matches to their previously reviewed appearances.

Frozen metadata:
`artifacts/ipad-final20-standard-safe-artifacts.json`,
**24,017 bytes**, SHA-256
`41acf5cf92aca618821a75dc7c9591c1c22858c23f5e3a4616c536d58a909690`.
The per-image manifest keeps all fresh source/run/capture identities and
records each pixel-review reuse explicitly.

### Selected final20 standard iPad originals

| Original delivery filename | Bytes | SHA-256 | Visual finding/caption |
|---|---:|---|---|
| `ipad-final20-reader-dark-theme-selected.png` | 305,218 | `f97e4bd45962d564a05183aa8b7553b5b1631f79952c5567dde35ab40f3838d9` | iPad Display: explicit Dark selection in the existing reader theme chooser. |
| `ipad-final20-reader-ai-chat-empty-compact-dark.png` | 286,360 | `7a8c69bef4bf17b0e0df18721782893e000cec583734c997fe55ad32bc4ef95f` | iPad Dark reader: compact AI guidance and composer. |
| `ipad-final20-reader-ai-chat-answer-mock.png` | 330,092 | `250443d6e7a7407c9174eeddedd85faad58bc7193674daf882604dbe14be7172` | iPad Dark reader: deterministic MOCK answer, attribution and composer. |
| `ipad-final20-library-dark-list.png` | 115,036 | `2229c306acb04e7e9f64b82a5996b03f90630ad6c90dd2def53941dd5ae3fd2e` | iPad Dark library: list layout, metadata and sorting. |
| `ipad-final20-library-book-context-menu.png` | 151,713 | `8ab66f9d8d11b5b17b7b97c7bf80139e4c9941de492d7b63ff1f1654b1506ec3` | iPad Dark library: preserved book actions in the native context menu. |
| `ipad-final20-library-empty.png` | 127,552 | `7b21a47d49c3ff961a466b52e187299743468308f740966a451c83e036ac5a98` | iPad empty library: complete format guidance and import actions. |
| `ipad-final20-library-import-picker.png` | 200,336 | `c97074852bdee69ffecbc50070ecf42ccc30d85dbd62e43a7e3a73674062dca8` | iPad native document picker with Recents/Shared, locations, tags, Close and Search; no recent documents. |
| `ipad-final20-reader-epub.png` | 224,671 | `3b4f0187e061dc594763a6e956c64310ed45e09453230b284dc8c4426e67f142` | iPad EPUB: readable main heading/body and retained chrome. The small running divider remains partly beneath the existing floating toolbar. |
| `ipad-final20-reader-contents.png` | 279,848 | `c3eb8175dd7e8c6e7a78258d4746faddee36d1b16b2307c7ff9387076fc6cb9f` | iPad contents: chapter filtering and the preserved chapter list. |
| `ipad-final20-reader-annotations.png` | 292,404 | `357d5caffe18a22e1b8d06f52ffb243cf2739898f0aa924052a32366363521ff` | iPad annotations: all four tabs, Export and native sheet dismissal. |
| `ipad-final20-reader-display.png` | 333,969 | `2f011c72e1df95927db59dfb3d5aa210f7bad3e2a400b202292a745400716498` | iPad Display: Paper selected, five themes and custom background entry. |
| `ipad-final20-reader-search.png` | 314,486 | `9238b408a4365b33cb4593a6b568b35b631c062fd5ca5bf7a17406641fe3214b` | iPad Search: complete field and guidance above the native keyboard. |
| `ipad-final20-reader-more-menu.png` | 509,074 | `4f21281dbc1d5f4db36f66cc490d5303e063609438434068ae8ae5a1df796c00` | iPad More: all six actions fit; the background running divider retains its documented floating-toolbar overlap. |
| `ipad-final20-reader-book-details.png` | 331,835 | `8e07608ed7d1bf2d4ce6ea6808c9c3e849546e39456b80f9340f202a4736842e` | iPad book details: cover, metadata and native centered sheet. |
| `ipad-final20-library-light-grid.png` | 518,831 | `adda7dbfb60a7fc51aa0443e7d3f1268ee8f135c9a6aa25f902360bbc9b142e1` | iPad portrait library: four columns of books and the complete toolbar. |
| `ipad-final20-library-search.png` | 219,030 | `09242ba4801cc2507374b8ceef3e19dc361405226908ecd3cdddd8df61084ee8` | iPad library search: matching fixture above the native keyboard. |
| `ipad-final20-library-reading-sources.png` | 565,463 | `fb4534b322e9d20253862e90175f48e2ade1b89afe289ed88e2599274ff32d63` | iPad reading sources: Library, HebrewBooks and catalog management. |
| `ipad-final20-library-collections.png` | 423,175 | `f7ef95b6616dfa1cd05fd49eff73bdad5a30ad3bc86cf097b3178871dda465d5` | iPad collections: All Books, collections and New Collection. |
| `ipad-final20-library-opds.png` | 451,385 | `24436a17eb078d1c4a9bdd26979002fc741424600165c11cdda9540984af71f5` | iPad OPDS: catalog-management empty state and add actions. |
| `ipad-final20-settings-overview.png` | 463,227 | `89602c88e0020f8fd9a2c291039bac4c7fe8005a39a89055ae8aaf5ff764fed5` | iPad Settings: profile, Stats, sync and reading-source options. |
| `ipad-final20-settings-support.png` | 464,159 | `da106b673d6fc8f854e48f15930030b0811ddb0ef54f27e34b822b45e3329ce5` | iPad scrolled Settings: data-sharing control, Replacement Rules, HTTP TTS, Diagnostics, Help and Version remain readable. |
| `ipad-final20-settings-ai-capabilities.png` | 495,947 | `7a70bfee272ed7562ed3cf3318c6779e78d0a053582d3538e8c3d6d3a6f0957c` | iPad AI capabilities: retained permission, OCR and MCP controls. |
| `ipad-final20-settings-semantic-model.png` | 533,310 | `37c5aada17e996781274f9706d6cfeb0208e4297d5e95c0d81b2ddccfa2398f2` | iPad semantic model: status, download action and existing backend guidance. |

## Final20 iPad Hebrew and AX5 review

The Hebrew/XXXL and actual system AX5 groups each passed **1/1**, with no
failed or skipped cases, bringing the standard/trait iPad total to **8/8**.
All six staged PNGs were independently verified for byte count, SHA-256,
PNG signature, stored dimensions and EXIF orientation. Five are selected;
the later AX5 Settings image duplicates the pre-scroll profile pixels and
remains preserved outside the primary gallery.

Four selected originals were inspected directly. The portrait Hebrew
library judgment is carried forward from the personally reviewed
historical original only after exact byte/SHA equality and the new final20
capture provenance were verified. Its actual source remains
`b0e716dc214bda680f6053f7c312896ba7784250`.

- **RTL landscape:** a right-hand sidebar, mirrored toolbar and five-column
  shelf fit at 2360 × 1640 display pixels. The Settings sheet mirrors profile,
  Stats, chevrons and Done without a header collision.
- **Actual AX5:** the library keeps separate action, Import and Sync rows;
  the scaled sort control sits on its own row. Settings stacks the profile
  vertically so the complete monthly summary and Stats remain visible.
  The form continues through its existing scroll viewport.
- **Scope:** he_IL and actual system extra-extra-extra-large prove the shown
  layout direction and text-size case. Retained English labels are visible
  where translation is absent; this is not full Hebrew localization proof.
  AX5 is actual system accessibility-extra-extra-extra-large, not merely
  a launch argument that a modal could fail to inherit.

| Frozen safe metadata | Bytes | SHA-256 |
|---|---:|---|
| `artifacts/ipad-final20-hebrew-safe-artifacts.json` | 3,904 | `5965be396796e6085648dbb1e6bd5011f949a1d2da10ba06922c22d015ec004c` |
| `artifacts/ipad-final20-accessibility-safe-artifacts.json` | 4,056 | `8970a005bbd3165dfcaa5523651711cb7402692f5316ba03133bbebf63ae331e` |

Portrait originals store/display at 1640 × 2360. Landscape originals retain
1640 × 2360 storage with EXIF orientation 8 and display at 2360 × 1640.

| Selected original | Bytes | SHA-256 | Display pixels | Observed result |
|---|---:|---|---|---|
| `ipad-final20-library-hebrew-large-type.png` | 536,126 | `4451159045cf36f2a7754ec4968d1e71e04eb161f9e523f46b1433b97ea58f50` | 1640 × 2360 | iPad Hebrew-locale XXXL portrait: mirrored library and four-column shelf, with the same personally reviewed pixels as the retained historical original. |
| `ipad-final20-library-hebrew-landscape.png` | 531,327 | `b24b1545ff6ce994403c2a1c76f0d40d0f50e4f775e49d47d635fd020f801039` | 2360 × 1640 | Direct original review: full-screen landscape renders a right-hand RTL sidebar, five-column shelf and mirrored toolbar. Labels, all six sidebar destinations and controls fit; long fixture titles use deliberate ellipsis. Hebrew locale demonstrates RTL layout while retained English labels remain untranslated. Native resize handle is visible; this frame is full-screen, not narrow-window evidence. |
| `ipad-final20-settings-hebrew-landscape.png` | 471,315 | `f44213dd657bac3fe8a3c1217d8ca48a5caa3ed3025ddafc025be8190a732795` | 2360 × 1640 | Direct original review: RTL landscape Settings is a bounded native sheet with a readable serif heading and left-side Done, mirrored profile/Stats and navigation chevrons, complete visible Cloud & Sync rows and AI toggle guidance. Lower form content continues in the existing scroll viewport; no header or visible control collision. |
| `ipad-final20-library-accessibility-type-ax5-with-sync.png` | 421,074 | `eb9a3409255a343f4292fa7681de6e09fd2dc7441104b708f911ff0a4dbfa469` | 1640 × 2360 | Direct original review: actual AX5 iPad library keeps fixed optical toolbar icons and separate large Import/Sync rows, a readable scaled Library/count, a separate scaled sort row, and a three-column shelf. Text and controls do not overlap; long book titles retain deliberate two-line truncation. |
| `ipad-final20-settings-accessibility-type-ax5-profile.png` | 462,667 | `f9270f0581c6126802f891fcd1ceed787d13c23cf55296374265cff330ae2a59` | 1640 × 2360 | Direct original review: actual AX5 Settings keeps title and Done separated, with the profile stacked vertically. Your library, full monthly summary and Stats button remain complete; WebDAV label is readable and the existing form scroll continues below the viewport. No new collision or profile truncation. |

## Final20 native-window review

The official case
`ReadrInterfaceWindowTests/testNativeNarrowWindowRetainsLibraryReaderSettingsAndState()`
passed **1/1**, with zero failures or skips, in **423.199 seconds**.
All 26 exported original PNGs were independently checked for size, SHA-256,
PNG signature, stored dimensions and EXIF orientation. Sixteen stable
states replace the corresponding controlled19 selections. Ten transition
or unnecessary duplicate states remain preserved outside the gallery.

The safe manifest is
`artifacts/ipad-final20-window-safe-artifacts.json`,
26,478 bytes, SHA-256
`c8ba11b5d1e661984a464f50bba1085720b6dbffd2acf48b252392540b94937f`.
The separately verified current-run frame record is
`artifacts/ipad-final20-window-geometry-safe-artifacts.json`, 7,601 bytes,
SHA-256 `f5c9c9546b1fd9eade6eb2917621950cab14d1ddeaf0ea4db2a61f5074fd080f`.
Each original is stored at 1640 × 2360 with EXIF orientation 8 and displays
at **2360 × 1640**.

### Observed behavior

- **Restoration:** the directly inspected loaded/restored wide-reader
  pixels keep Library, title, Search, Bookmark and More below the status
  band. Main headings, paragraphs and footer actions remain readable.
  The loaded original and all four restored samples have identical
  verified bytes: 338,957 bytes, SHA-256
  `dfcf03f69742f451f7fb0a5fa31d03d1c7eecd5552de93a038f5da3881cb6f82`.
- **Preserved overlay:** the small running Chapter One divider remains
  partly behind floating chrome. The directly inspected hidden companion
  exposes the full divider while the document heading/body stays fixed.
  This is not a claim that every document label is unobscured when chrome
  is visible.
- **Native widths:** Settings and Back clear the iPadOS control pill at both
  settled widths. The minimum-width library wraps its toolbar, reader title
  truncates deliberately, and body/footer controls fit. Widening restores
  the sidebar, brand and retained library state.
- **Sheets and routes:** the completed case verifies actual Settings → Done
  and Reader → Back destinations at both widths, all six More actions,
  Book details, Replacement Rules and widening returns. Directly inspected
  wide AI/Settings sheets fit. Narrow/minimum sheet pixels match the
  personally reviewed controlled19 originals exactly.
- **Review method:** four changed stable originals were directly inspected.
  Eleven selected states match controlled19 originals byte-for-byte, and
  one loaded reader state matches the directly inspected same-case restored
  original. Every selected record identifies its comparison source while
  retaining its fresh final20 attachment and capture time.

### Current-run geometry

The validation owner read these frames from the completed final20 AX
snapshots; they are not carried forward from controlled19.

| State/control | Screen-point frame |
|---|---|
| Settled narrow window | (304, 0, 572, 800.5) |
| Settled minimum window | (403, 0, 375, 800.5) |
| Restored wide window | (0, 0, 1180, 820) |
| Minimum Settings | (469, 42, 44, 44) |
| Minimum Back | (469, 32, 44, 44) |
| Wide Back, loaded and restored | (14, 32, 62, 44) |
| Wide Search, loaded and restored | (1034, 32, 44, 44) |
| Wide Bookmark, loaded and restored | (1078, 32, 44, 44) |
| Wide More, loaded and restored | (1122, 32, 44, 44) |
| Actual Chapter One heading, loaded and restored | (16, 119, 190, 40) |

Native sheet screen measurements are distinguished from source layout
sizes. The controlled19 Display Done screen frame was 42.769 points beside
a 556-point sheet in a 572-point window; source layout remains 44 points
and native dismissal succeeded. This report does not assert that all
native presentations expose unscaled 44-point screen frames.

### Selected final20 window originals

| Original filename | Bytes | SHA-256 | Observed result |
|---|---:|---|---|
| `ipad-final20-window-wide-sidebar-ai.png` | 272,052 | `6ab4b9e4dbbdc93871dbbf17eef902073b084bb9870aeb5c9e154ee5de8b9a87` | Wide sidebar AI Chat: compact guidance, Done, context/source controls and the composer fit in the native landscape sheet. |
| `ipad-final20-window-wide-sidebar-settings.png` | 289,194 | `3ad69ea82040fb6f8e25af6fbe1dbab548f49b4b7726613d7a12313b38cbe0a7` | Wide sidebar Settings: serif heading, Done, profile/Stats and visible sync/AI rows fit in the native landscape sheet. |
| `ipad-final20-window-wide-reader-visible.png` | 338,957 | `dfcf03f69742f451f7fb0a5fa31d03d1c7eecd5552de93a038f5da3881cb6f82` | Loaded wide reader before hiding chrome. The floating toolbar partly covers the small running divider; the main heading and body remain readable. |
| `ipad-final20-window-wide-reader-hidden.png` | 300,142 | `375adbfa8be3d6d3ed8de965cfccd98798b2d7ba59ca18e6bede5d263abe1cd7` | Hidden-chrome companion directly inspected: full running Chapter One divider is visible; main headings and paragraphs remain at the same screen positions as the loaded/restored state. No scroll or reflow is inferred from hiding the overlay. |
| `ipad-final20-window-wide-reader-restored-settled.png` | 338,957 | `dfcf03f69742f451f7fb0a5fa31d03d1c7eecd5552de93a038f5da3881cb6f82` | Restored wide reader directly inspected: Library/title/Search/Bookmark/More remain below the status band; main chapter headings, paragraphs and all footer actions are readable. The small running Chapter One divider remains partly under the preserved floating toolbar. The loaded baseline and restored samples have identical verified bytes. |
| `ipad-final20-window-narrow-library.png` | 2,184,133 | `3b7f1958e052c015130c4d06246fdeda9ba66f37625303dc05cd59d4c7ecea49` | Settled 572-point native window: Settings clears the system control pill; library actions, sort and book row fit. |
| `ipad-final20-window-narrow-reader.png` | 2,363,967 | `cb9e8bf16ff10a5ecb32be01802e893b2f67c4a61673b657c4551c17195a5d5d` | Settled 572-point reader: Back clears the system pill, body reflows and footer actions fit. The small running divider remains beneath floating chrome. |
| `ipad-final20-window-narrow-more.png` | 2,605,452 | `e4af4ae15c407584861cda4ad7cf18a6fa0713e6ff2487e7d016f3a3bf5e2bd8` | The 572-point reader More menu shows all six retained actions without clipping. |
| `ipad-final20-window-narrow-book-details.png` | 2,290,608 | `cece888a5da40cb567aaf0aaaa6c3d82576cf864ddde3ce97218ca80ecbb0382` | Book details in the 572-point native window: full title, author, metadata, cover edit and Share remain visible. |
| `ipad-final20-window-narrow-display.png` | 2,404,398 | `e47268b614f0f7cd39c010754d66d18ac6ece026ebd893730cbc81157a60aced` | Display in the native narrow-window sheet: Done, five themes and Custom Background remain readable. |
| `ipad-final20-window-narrow-settings.png` | 2,224,357 | `0f06da707d3d37b17c35320d616f4787b31a08a4bb1733ce75a89fe3762a8473` | Settings in the 572-point window: profile, Stats, sync and AI configuration rows fit. |
| `ipad-final20-window-narrow-replacement-rules.png` | 2,256,894 | `0123922cfeafde630a53bfdfa8272f6899ea9ad9f6097be34fe99a5032f83f5e` | Replacement Rules reached from narrow Settings: navigation controls, applicability guidance and empty state fit. |
| `ipad-final20-window-minimum-library-ready.png` | 2,785,900 | `e45f914be9b24c58fdcd95ad543f4c971353a767e39fc76c54f4873a91a0b41f` | Settled 375-point native window: toolbar wraps and Settings stays clear of the system pill. |
| `ipad-final20-window-minimum-settings.png` | 2,812,160 | `e83159899e9918e7fe91443f8bfe954ab9630a0bd550e03f9f5f3bd2cd4f8d27` | Settings in the 375-point native window: profile text wraps beside Stats, and Done remains visible. |
| `ipad-final20-window-minimum-reader.png` | 2,914,540 | `11d4ba5b80238df984241bfb4c30bfa18bf1e7f4a002b56602f2d87bcfb4896a` | Settled 375-point reader: Back stays clear of the system pill; title truncates deliberately while body and footer actions fit. |
| `ipad-final20-window-wide-restored-after-minimum.png` | 179,417 | `762b52fb3af5b18c5629e9fd0ce9d8e499965684b7148704b003bdacb8993072` | Widened back to 1180 points: the full sidebar, brand, toolbar, selected source, sort and book state return. |

## Final20 real-file format review

All four cases passed, with zero failures or skips, on the same final20
application/test source. The selected images are original **XCUIScreen
attachments from the completed XCTest cases**, all directly inspected.
The separate host `simctl io screenshot` renders and Back-to-Library
attachments remain preserved as supporting evidence; they are not relabeled
as XCTest captures.

The iPhone 17 Pro format simulator uses iOS 27.2 (24B8117), English,
portrait and Light appearance. Text size is labeled **default / no
override**, not an independently measured AX category. Each selected
original stores/displays at 1206 × 2622, EXIF orientation 1.

### Render observations and scope

- **TXT:** the actual chapter heading and paragraphs are readable, with
  the retained top controls, chapter/progress state and all footer actions.
- **Markdown:** headings, emphasis, strong text, list items and link styling
  render visibly. The document's existing attributed-string typography and
  scroll behavior are preserved.
- **PDF:** actual white pages render with the document's dense source
  typography, Page 1 of 6, remaining-page count and shared reader actions.
- **Native Kindle:** actual front matter, hyperlinks and book typography
  render through the native Foliate path with conversion disabled. The
  title truncates within the toolbar; chapter state and footer controls fit.
  The committed fixture contains real MOBI content. This is **not a claim
  of complete KF8/AZW3 variant coverage**.

The owning runtime lane verified imported fixture bytes, rendered content,
chrome and the actual return to Library. These specific fixtures do not
establish every encoding, file size, protected format or document variant.

| Format | Committed fixture | Input bytes | Input SHA-256 | Completed case |
|---|---|---:|---|---|
| TXT | `war-and-peace` | 1,705 | `bd8285a80f01df96dedd20a02178043afb85c0b499127e300baf57b7f1ed7508` | 1/1 passed |
| Markdown | `mini-markdown` | 925 | `963155b04610b17a19e93ecd96dcca4201dcd6b1d2b959dc462e8dfcd1487754` | 1/1 passed |
| PDF | `multi-page-pdf` | 23,685 | `8544a14e3b040d07a5184b569e84ecaca24e117bcee2aa1c3e89bc7f6f273095` | 1/1 passed |
| Native Kindle/MOBI-content | `mini-azw3` | 128,650 | `fadbaa44ae1f5130992b0c9fa795b90796900c6b56b9d19af4d49c5dccf27d33` | 1/1 passed |

### Original render inventory

| Selected original | Bytes | SHA-256 | Observed result |
|---|---:|---|---|
| `formats-final20-txt-rendered.png` | 302,977 | `da2c4a469eba548ba5975b32f40f81be525bdfd169eef79f7d0cceeb2036ef1d` | TXT fixture: readable chapter heading and plain-text paragraphs, with the retained top controls, chapter/progress state and all four footer actions. The text continues through its existing scroll viewport. |
| `formats-final20-md-rendered.png` | 325,485 | `ed6c062ffbdee3bf21d90209d7e44505da90fbf3cd9e0c502ea7fc4ece9517a2` | Markdown fixture: chapter headings, emphasis, strong text, list items and link styling render visibly; shared reader controls remain readable. Document typography and scrolling remain the existing renderer’s behavior. |
| `formats-final20-pdf-rendered.png` | 901,466 | `2384c567d81b2afdc451627166ee8010a78877b06ecc99b6e63a8e92eb71b26d` | PDF fixture: native white document pages render within the reader, with Page 1 of 6, remaining-page count and the retained top/footer actions. The document’s own dense page typography is preserved. |
| `formats-final20-azw3-rendered.png` | 341,225 | `3c4b5e0e6b566ca3c62c016c4a1ad936a078863377849d9d463e934378695440` | Native Kindle fixture: real document front matter and hyperlinks retain their book typography. The long title truncates within the toolbar; chapter state and all footer actions remain visible. Conversion is disabled. |

| Frozen safe metadata | Bytes | SHA-256 |
|---|---:|---|
| `artifacts/formats-final20-txt-safe-artifacts.json` | 4,071 | `d4485c37702a3fd40e031c2d0caafa03e102ba5c66d154341feb4034007ac6bf` |
| `artifacts/formats-final20-md-safe-artifacts.json` | 4,054 | `3b59b3f51fa39e2a8cac0f899a5250d8bc02ae0e8d56a71c4c9d24fbf6e0b906` |
| `artifacts/formats-final20-pdf-safe-artifacts.json` | 4,079 | `e5a8893ad73497b7091d11e26c3b37abe6062ae8bec5d12d4f9cdb7ca913e67c` |
| `artifacts/formats-final20-azw3-safe-artifacts.json` | 4,136 | `68e83047cd3984e642d4a75a588b6fc5c9bab3a190439ff9db317a8d7c35bc35` |

## Scope, limits and gallery delivery

The primary gallery contains **76 unchanged final20 originals** and no
controlled19, prior-source666, failed diagnostic or keyboard-onboarding
frame. Its `accepted-screenshots.json` records each capture's exact source,
case, fixture, device/runtime, traits, byte count, SHA-256, stored/display
dimensions and any explicitly identified reuse of personal pixel judgment.

The offline package contains `index.html`, `README.md`, the accepted
manifest and relative `screenshots/` PNG paths. The index embeds its display
metadata and CSS and has no script, remote font, network fetch or external
asset dependency. Landscape images retain their EXIF orientation. ZIP
integrity is recorded externally in `gallery-integrity.json`, so no archive
is asked to contain its own final hash.


Archive verification recovered all **79 entries** and matched the byte count
and SHA-256 of every original PNG and metadata file. Static HTML inspection
confirmed all 76 relative image references resolve to included originals,
with no scripts, event handlers, remote assets or fetch dependency. This
structural check is not a claim of a separate browser runtime session.

The report itself is outside the ZIP, so the following archive identity has
no circular self-hash dependency.

| Delivery artifact | Bytes | SHA-256 |
|---|---:|---|
| `VReader-Readr-Interface-2026-11-29.zip` | 44,117,886 | `eaaca6c6cbfadae6784911ad37796f8f8b985adb4c707617d7bb98822d5d0539` |
| `accepted-screenshots.json` | 229,501 | `7b762132332759258858b8cc7877d6d42b7b4bdac2b26ac63240b8c27168074b` |
| `index.html` | 81,944 | `f05ff92618eada47d3fa6d22a656b2f654fdd3991006a7dcd27a6a71b933072c` |

- These are simulator observations on the named devices/runtime, not
  physical-device usability or every iOS version.
- Native-window evidence is English, system Large and Light/Paper. It does
  not establish every window arrangement, hardware model, text category or
  language combination.
- Hebrew captures establish he_IL, RTL layout and actual system XXXL. They
  do not establish complete Hebrew translation or Hebrew-book typesetting.
- Actual system AX5 is separately proven for the shown library and Settings
  states. The image review is not a full VoiceOver interaction audit.
- Mock-provider images do not prove live cloud AI, MCP, OCR, local inference,
  remote model downloads, backup synchronization or external catalog service
  availability.
- Display screenshots retain the Paper, Sepia, Dark, OLED and Photo choices.
  Actual Paper/Light and explicitly selected Dark appearances are reviewed;
  this gallery does not claim every custom-background/theme combination.
- Annotations retains its original Export plus native dismissal contract.
  A custom trailing Export action does not imply a separate fallback Close.
- Reader content typography and floating chrome remain distinct: source
  document text may continue under the retained overlay, including the
  explicitly documented running-divider case.

Final build and engineering-gate results belong to the linked validation
documents. Visual completion here is limited to the stated evidence and does not make a
blanket claim about every service, book or operating condition.

## Historical appendix

### Controlled corrected-source19 evidence retained separately

Focused19 passed 1/1 with zero failures or skips in 399.897 seconds on
`5417477156b00b5bf233416ffccd110c30bf8889`, using the same corrected
application tree. Sixteen stable originals were personally inspected,
including the loaded/hidden/restored reader, genuine narrow/minimum windows
and widened sidebar. The integration owner independently cleared priority
states before final20 began.

All 27 focused19 originals remain intact. The 16 reviewed selections and
their original source/capture identities are preserved in
`controlled-window19-screenshots.json`. **No controlled19 PNG is included
in the primary ZIP**: the primary selection now uses fresh final20
equivalents. Pixel judgments are reused only when the new originals match
the verified earlier bytes exactly.

| Retained controlled metadata | Bytes | SHA-256 |
|---|---:|---|
| `artifacts/window19-safe-artifacts.json` | 22,757 | `7344f28949904653c85986917257e618ba29e4872dadbed55e5972c8f44cf1c3` |
| `artifacts/window19-settled-geometry.json` | 2,984 | `eca602b579ef6252a90dcf466139298053e8e084cd7b40d94acc4db7e314e160` |

### Preserved prior-source visual work

The source666 final15 selection contains 57 reviewed originals: 27 phone
interface frames, 26 iPad interface frames and four real-file format renders.
They retain source
`666ee77be0bace35842e2fb3e0b9e62f3d4eefde` and their original run/capture
identities in `historical-screenshots-source666.json`
(119,929 bytes; SHA-256
`2fcdc1f17ef40f49b35bf41918712d9b32b41d331d50f5e45b8f68fce86a9c8d`).

Those prior-source UI/format gates passed, but later focused window tests
found additional presentation defects. The old images therefore remain
historical rather than primary corrected-source acceptance.

The complete expanded historical review checkpoint is preserved as
`VISUAL_REVIEW_2026-11-29_HISTORICAL_CHECKPOINT.md`
(75,820 bytes; SHA-256
`0483b6ef123d4f7614dcf1bc67241862683f7657cf1601a1cea96b5cca1e65d0`).
The earlier published report is retained in Git history at
[the 51cf06c6 visual checkpoint](https://github.com/davidpovarsky/vreader/blob/51cf06c6b0ddde1b8c0a695128a43741ecf4ee10/docs/readr-ui/VISUAL_REVIEW_2026-11-29.md).

### Diagnostic trail retained outside acceptance

| Diagnostic | Actual finding | Frozen metadata SHA-256 |
|---|---|---|
| Probe16 | Hidden chrome reveals the running divider without body movement; restored toolbar collides with the status band. Survey pass did not prove native resizing or visual restoration. | `dfd078a9fdd50495e896fcab9379d7ebb84353ac72fed2618c1a75e7bf8f9e05` |
| Probe17 | Genuine 375-point window; system pill overlaps the former Settings/Back region. The case later fails its native-sheet screen-size assertion. | `a17002f5e8b2807f4d6a3636d1137ffcb01df7c7519e4bd0a96bc8a3319141e7` |
| Probe18 | Persistent restored-toolbar collision at three bounded times; 572-point pill overlap. Initial visible body is blank, so it is not a loaded baseline. | `b0560382fd9ee2a6b140c025987022454e0e3f83fa0e046abc8c8b0ea5067f60` |

The named metadata files are `artifacts/probe16-safe-artifacts.json`,
`artifacts/probe17-safe-artifacts.json` and
`artifacts/probe18-safe-artifacts.json`. Their original PNGs remain intact
and excluded from the primary gallery. Focused19 and final20 supply new-source, loaded-baseline and
actual-navigation evidence for the correction; they do not rewrite the
earlier failed observations.
