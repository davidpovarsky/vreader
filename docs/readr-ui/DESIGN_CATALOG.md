# Readr visual language catalog for VReader

Reference audit: 2026-11-27, structurally corrected on 2026-11-29. Reference repository: [readr-ai/readr](https://github.com/readr-ai/readr), pinned at [`acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef`](https://github.com/readr-ai/readr/tree/acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef). The catalog describes **Readr's implemented iOS/macOS UI** and the VReader adapters. It does not certify that a VReader build has passed visual comparison. The earlier palette-focused delivery was rejected by the user; current component reconstruction and acceptance are tracked in [COMPONENT_PARITY_2026-11-29.md](COMPONENT_PARITY_2026-11-29.md).

The corrective code is maintained on the private `chatgpt/readr-component-correction` branch and built on the user's authorized Mac through Oracle. Automatic approval review blocked publication of the new source to the public GitHub repository; the published `chatgpt/readr-interface` remains at documentation checkpoint `9e7a1d4` until destination-specific publication approval. This does not prevent private implementation or validation.

## 1. Scope and preservation contract

The requested result is VReader wearing Readr's visual language. VReader remains the application: all existing import formats, library sources, collections, sorting, search, reader engines, pagination, bookmarks, annotations, AI providers/agents/MCP, OCR, translation, speech, backup, settings, data, and menu actions remain available. Readr's smaller feature list is **not** a specification for removing VReader features.

Translate appearance and composition; keep VReader view models, state ownership, callbacks, routing, accessibility identifiers, persistence keys, and feature flags. Do not import ReadrKit, substitute its reader, replace VReader's annotation model, or overwrite saved reader preferences. An inherited VReader menu may be visually regrouped only if every original action remains reachable and retains its action/disabled/destructive semantics.

Readr calls this language **Marginalia**: warm paper surfaces, restrained hairlines, serif reading headings, plain system sans for controls, book jackets as the visual focus, and a reserved iris accent for AI. The appearance should feel like a quiet library, including on content-heavy VReader screens that Readr does not have.

## 2. Evidence hierarchy

1. The user's supplied Readr originals `IMG_0911.jpeg` and `IMG_0912.jpeg`, defining the requested composition and visible labels.
2. Actual iOS view code and `App/Design/Theme.swift` at the pinned commit, plus fresh captures of that exact running Readr build. iOS native navigation is distinguished from its macOS-only custom components.
3. Repository screenshots and `docs/DESIGN.md`, used for supporting intent where they agree with those primary references.

The pinned source uses Ebooks / Highlights / Not started yet, while the supplied
screenshots use Books / Highlights & Notes / Recently Added. The VReader
adaptation deliberately follows the supplied labels and uses actual import
timestamps for Recently Added. A source-version difference must not be hidden
as an exact screenshot match.

The checked screenshots include `docs/screenshots/hero-reader-ask.png`, `library-providers.png`, and `appstore/screenshots/ipad-13/01-library.png`. They are older than some source fixes. Do not reproduce the older doubled navigation/content title, the old "Not started" caption under every book, or a screen's outdated toolbar arrangement. Current source fixes them.

Important source/spec differences:

| Topic | Current implemented source |
| --- | --- |
| Default reader type | New York/system serif, 18 pt; allowed source range 13–30 pt |
| Default extra line leading | `normal = 0.24 × fontSize`; compact 0.10, relaxed 0.52. The older design text's 0.52 default is stale. |
| Cover hover on Mac | A 3 pt upward offset with 0.18 s ease-out and a deeper shadow, rather than the old spec's 1.04 scale. |
| Highlight picker | Amber, sage, slate, clay; lavender still renders existing highlights. VReader's full palette must stay available. |
| Navigation title | One in-content serif title on shelves; no duplicate iOS navigation title. |
| Progress for unopened books | Bare track and reserved blank caption line, no repeated "Not started" label. |
| AI accent | Generic back controls/notes/export use neutral ink. Iris identifies AI moments. |

## 3. Color tokens

Source: `App/Design/Theme.swift`. All values are sRGB. The three themes are presented as **Paper / Sepia / Dark**; original persisted Readr identifiers are `paper / sepia / night`. VReader must keep its own persisted identifiers and map visual tokens rather than rename stored values.

| Semantic token | Paper | Sepia | Dark |
| --- | --- | --- | --- |
| Chrome/background | `#EFEBE1` | `#E4D8BD` | `#131109` |
| Paper/page/card | `#FAF7F0` | `#F3E9D0` | `#1E1B14` |
| Elevated/popover/form | `#FFFFFF` | `#FAF2DD` | `#282419` |
| Primary ink | `#26221C` | `#3B3020` | `#E7E0D1` |
| Muted/secondary | `#7E7669` | `#83745B` | `#9C9483` |
| Faint/tertiary | `#A89F8F` | `#A29170` | `#6F6857` |
| Hairline | Ink at 14% | Ink at 17% | Ink at 15% |
| Iris/AI/link | `#5B57C7` | `#5B57C7` | `#938EE9` |

Color has a role. A generic action is ink or muted ink. Primary generic CTAs are ink-filled with contrasting paper text. AI entry points, source chips, thinking indicators, and AI composition CTA use iris. Destructive actions preserve the native destructive role and red signaling. Status green/orange/red remains semantic and includes a text label; it is not recolored to iris.

The faint token is for subdued metadata, not essential instructions or interactive text that needs stronger contrast. Preserve VReader's accessibility contrast settings; do not force faint text where a readable muted token is needed.

### Deliberate VReader accessibility adaptations

The implemented VReader presentation tokens strengthen the reference's small secondary text: dynamic `ReadrDesign.muted` uses `#71695D` in light and `#ADA493` in dark; its `faint` uses `#71695D` / `#9C9483`. Reader-theme-bound `ReadrPalette` uses ink at 73% (light) / 75% (dark) for secondary text rather than the very faint reference value. Source defaults in the tables above are preserved as research; these stronger production values are intentional. Fonts scale with Dynamic Type, touch controls keep a 44 pt target, and source chips wrap from semantic leading in RTL.

#### Contrast and layout adjustments required by the adaptation

- Night iris (`#938EE9`) with white text measures **2.88:1**. Filled AI controls therefore use the dark canvas as `onIris` in the dark family, while light iris retains white text: approximately 6.55:1 in Night, 5.27:1 in Photo and 5.78:1 in the light family. This applies to send/stop, selected language/scope, source-count and confirmation controls.
- The Sepia canvas is darker than VReader's previous sheet. Light-family secondary ink at 72% measured **4.42:1** on `#E4D8BD`; the adapter uses **73%** so the existing 4.5:1 AA gate remains meaningful. No contrast assertion is relaxed.
- Inactive toggle and segmented-control tracks use `ReadrPalette.controlTrack`: Readr ink at **34%** in the light family, white at **16%** in the dark family. The actual Sepia paper surface yields **1.90:1**, clearing the retained 1.8:1 track threshold; Paper yields **2.05:1**. The original `ReaderThemeV2` model and document tokens remain unchanged.
- Destructive presentation text uses `#B23D37` in light themes and `#E88F8F` in dark themes. The light value measures approximately 4.81:1 on Sepia paper. Native destructive roles and confirmation behavior are retained.
- A 44 pt hit area may surround a smaller visible control. The corrective reader uses native toolbar groups: actual detail width at least 700 pt plus a regular size class places tools above; narrower detail places remaining tools in the native bottom bar. Compact Catalog Save and Bilingual actions use accessible glyphs; regular width retains the language pill. All original callbacks and identifiers remain intact.
- Language grids use adaptive columns and a single column at accessibility text sizes. Summary scopes and model chips wrap, including right-to-left placement. Language/mode controls and confirmation action groups can stack. The summary language popover measures its control anchor instead of assuming a fixed vertical offset, and its language grid scrolls within the available sheet height.
- The AI sheet retains VReader's provider picker below its Readr-style heading so long provider names do not displace Done. Source summaries, translated content, all three Summary/Translate/Chat tabs, all provider profiles, language choices, granularity choices, re-translation styles, model choices, term options, and cancel/stop/retry actions remain available.
- Generic Diagnostics actions use neutral ink. Iris is reserved for AI-related surfaces; green, red and orange status cues retain their meaning and text labels.
- At accessibility text sizes the Settings profile card stacks its heading, reading totals and Stats action. Below 600 pt or at accessibility text sizes, Library sort moves into the native actions menu alongside the retained extra VReader commands; Settings and Import remain direct. The sort label scales with Dynamic Type.
- In the medium-height AI sheet, empty-chat guidance uses a compact leading row: a decorative 24 pt symbol beside the original dynamic headline, with vertical wrapping. Removing the fixed 60 pt gap keeps the existing guidance in the visible message area without changing the composer or conversation state.
- The custom More menu groups its action identifiers explicitly and declares its existing modal presentation to accessibility. The standard accessibility escape action invokes the existing dismissal callback; every original row, gate and notification remains in place.

These are presentation adaptations to VReader's wider capabilities. No Readr reading engine, data model, AI provider configuration, consent policy, or translation pipeline is imported.

### Marker palette

| Marker | Paper | Sepia | Dark wash |
| --- | --- | --- | --- |
| Amber/yellow | `#EAD8A2` | `#E4CE8F` | `#E2BC68` at 32% |
| Sage/green | `#CBD6B2` | `#C4CFA3` | `#A3C078` at 30% |
| Slate/blue | `#C2D3E0` | `#BCCAD2` | `#7AA8CC` at 30% |
| Clay/pink | `#E9C8B8` | `#E3BFA9` | `#E29876` at 30% |
| Lavender/purple | `#D8CCE4` | `#CFC2DC` | `#B296DC` at 30% |

Readr's UI swatches use the opaque Paper values in every theme. Its note underline is the marker base color and does not insert a character into a book's text. For this VReader UI pass, existing annotation colors and rendered-document styles remain semantically intact; any use of these muted swatches is presentational.

### Placeholder book jacket palette

| Field | Ink |
| --- | --- |
| `#2F4356` | `#EDE6D6` |
| `#584434` | `#F0E7D4` |
| `#3E4A33` | `#EAE8D5` |
| `#5A3B3B` | `#F1E4DA` |
| `#3B3B55` | `#E8E6F0` |
| `#6B5A2E` | `#F3EBD3` |

The reference picks one flat field deterministically by title hash. VReader should keep stable book identity and cover loading/caching; custom cover artwork always takes precedence. Do not alter cover files or metadata to restyle their display.

## 4. Typography catalog

Source: `Theme.swift`, library views, `SheetHeader.swift`, reader popovers, Ask and annotation views. Values below are measured source defaults, not a reason to disable Dynamic Type. Prefer semantic/scaled equivalents on iPhone and iPad.

**VReader implementation:** `ReadrTypographyStyle` backs `.readrSerif` and `.readrSans` with `@ScaledMetric` and SwiftUI system font designs (`.serif` and `.default`). Sizes follow the local SwiftUI Dynamic Type environment without relying on private UIKit font names. APIs that must preserve a `Text` or `Font` value use an explicit locally scaled size; script-aware CJK fonts and language fallback remain available. Attributed emphasis inherits the scaled paragraph size. This appearance layer does not change VReader's document-font preferences or text-rendering engines.

Decorative marks and icons inside fixed visual slots keep their optical size: the AI star, compact bilingual badge, composer send/stop symbols and unboxed Settings glyphs. Their surrounding controls retain full touch targets and accessibility names; the adjacent readable labels scale. Chat context and source chips stack and wrap at accessibility sizes, and source-count badges grow vertically with their text instead of clamping it to 16 pt.

| Role | Reference treatment |
| --- | --- |
| Shelf/screen title | System serif, 24 pt, semibold |
| Home section title | Serif, 17 pt, semibold; adjacent count 11 pt faint sans |
| Empty-state title | Serif, 19 pt, semibold |
| Notes inspector title | Serif, 20 pt, semibold |
| Book title below cover | Serif, 13 pt, semibold, two reserved top-aligned lines |
| Book author below cover | Sans, 11 pt, one reserved line |
| Placeholder cover title | Serif, 15.5 pt, semibold, up to three lines |
| Placeholder cover author | Sans, 9.5 pt, uppercase, tracking 1.24, 75% cover ink |
| Mac sidebar wordmark | Serif, 15 pt, semibold |
| Mac sidebar row | Sans, 13 pt, selected semibold / otherwise regular |
| Section kicker | Sans, 10–11 pt, medium/semibold, uppercase, tracking 1.2–1.5 |
| AI sheet title | Caption2 semibold uppercase, tracking 1.5; `✦` subheadline iris |
| Reader chapter kicker | Sans, 11 pt, uppercase, tracking 2, faint, 26 pt below |
| Reader body | Selected reader face; default New York 18 pt. User preference remains authoritative. |
| Annotation quote | Serif, 14.5 pt, line spacing 6 |
| Annotation note | Sans, 12.5 pt, line spacing 4; `❋` muted note mark |
| Annotation locator / book progress | Sans, 11 pt, faint or muted; numeric values monospaced where useful |
| Search result chapter | Sans, 10.5 pt semibold muted |
| Search result snippet | Serif, 12.5 pt, two lines; match bold ink |
| AI body answer | Semantic `.callout`, line spacing 6 |
| AI answer headings | Semantic serif subheadline/footnote, semibold |
| AI/source quote | Semantic serif footnote italic, line spacing 4 |
| AI code | Semantic caption monospaced, horizontally scrollable |
| Note editor body | Sans, 12.5 pt |
| Listening sentence | Serif, 14 pt |

Readr offers New York, Charter, Georgia, Palatino, and San Francisco as reading faces. This is reference research only: VReader must retain all of its font choices, size ranges, custom fonts, spacing controls, and per-book overrides. Hebrew text should use the system's supported fallback and semantic leading alignment. Do not uppercase or letter-space Hebrew as if it were Latin small caps; URLs, model identifiers, and code remain legible in their own direction.

## 5. Shape, spacing, elevation, motion

| Primitive | Implemented reference |
| --- | --- |
| Hairline | 1 pt; cover edge 0.5 pt at black 8%; book progress 2 pt |
| Cover radius | 6 pt continuous |
| Field / quiet button radius | 8–9 pt |
| Sidebar selection radius | 7 pt |
| Information/annotation/provider card radius | 12 pt |
| Sent question radius | 14 pt |
| Listen card radius | 16 pt |
| Compact content inset | 20 pt library grid; 16 pt common panels |
| Regular content inset | 36 pt shelf/header/grid |
| Header | Top 26 pt, lower gap 8 Home / 20 grid |
| Shelf | Card width 150 pt, horizontal gap 24 pt; 12 pt vertical breathing room for shadows |
| Grid | Compact: adaptive 140–200 pt, gap 20. Regular: 158–220 pt, gap 26. Row gap 30. Bottom 36. |
| Common card padding | 14–16 pt; appearance popover 20 pt |
| Book shadow | Black 16%, radius 10, x 0, y 6 |
| Mac cover hover | y −3; extra black 20% shadow radius 14 y 10; ease-out 0.18 s |
| iPad cover pointer | Native `.hoverEffect(.lift)` hugging the jacket shape |
| Reader chrome visibility | Ease-in-out 0.2 s |
| Thinking dots | Three 5 pt dots, 4 pt gap, opacity 0.25–1, 0.45 s wave, 0.15 s stagger |
| Listen card shadow | Black 10%, radius 12, y 4 |

Surfaces are matte rather than a stack of glass panels. Empty space separates functional areas; rounded containers are reserved for actual grouped content. Honor Reduce Motion for loops/lifts and preserve touch target sizes (minimum 44 × 44 pt on touch) even when the visible icon or dot is smaller. At accessibility text sizes allow wrapping and vertical expansion instead of shrinking labels.

### Native iPad window controls and stable reader chrome

**Current reconstruction:** native `ToolbarItem` / `ToolbarItemGroup` now own
reader grouping, popover anchors and window-control avoidance. The in-content
Library header still uses the local `ReadrWindowBarProbe` because it is a custom
header beneath the system navigation bar. Its existing measured horizontal
insets remain. The engine mount, locator bindings and cached view models remain
stable on the split-view ancestor. Fresh resize, chrome visibility and actual
document-frame checks are mandatory; old custom-bar passes cannot be reused
as proof for the new native bars.

**Historical engineering context for the rejected custom reader bar follows.**
These measurements identify an existing risk and retained helper, not acceptance
of the corrective native toolbar.

The previous VReader build retained custom library and reader bars, which had to adapt to the
system's window controls as well as Readr's visual spacing. Real landscape
windows exposed leading-control overlap at 572 pt and the 375 pt minimum.
Repeated reader chrome restoration also exposed a stale top inset. Those
observations led to the isolated presentation correction `2c0c1fa7`,
without changing any reader's document layout.

`ReadrWindowBarProbe`, appended to the existing `ReadrDesign.swift`, observes
a transparent, noninteractive, accessibility-hidden UIView attached to the
specific bar. It samples the attached window's top safe area and
[`edgeInsets(for:)`](https://developer.apple.com/documentation/uikit/uiview/edgeinsets(for:))
using the public
[`.margins(cornerAdaptation: .horizontal)`](https://developer.apple.com/documentation/uikit/uiview/layoutregion/margins(corneradaptation:)).
Apple's [custom-bar guidance](https://developer.apple.com/videos/play/wwdc2025/282/)
describes this system adaptation for iPad window controls. Mac Catalyst uses
the existing layout-margin fallback because this API is unavailable there.

| Placement rule | Implementation contract |
| --- | --- |
| Horizontal breathing room | Use the greater of the existing design padding and the measured system inset, once per side. Do not add both or hardcode the traffic-light width. |
| RTL | Convert physical left/right measurements into semantic leading/trailing according to the actual layout direction. |
| Reader top filler | Use the current bar's own attached-window top inset; use the existing resolver only before the first local measurement. |
| Library top placement | Keep its existing top layout; apply only horizontal system avoidance. |
| Measurement | Probe the full-width outer bar after control padding. Coalesce changed values onto the main queue; reject detached or replaced-window callbacks. |
| Document and interaction | Preserve reader content insets, engine mount/lifecycle, callbacks, gates, identifiers and stored state. The probe receives no touch or accessibility focus. |
| Runtime regression | Load actual chapter content, compare visible/hidden/restored body frames, then use the native resize handle, real destinations and widening in one session. |

The controlled focused19 case passed on `5417477` at
2026-11-29T02:57:18Z. Its settled native windows were 572 × 800.5 pt and
375 × 800.5 pt; widening returned to 1180 × 820 pt. Before hiding and at
1.529, 2.334, 3.291 and 4.758 seconds after restoring chrome, all top controls
remained at y 32 and the Chapter One heading at (16, 119, 190, 40). The loaded
visible and all restored original PNGs are byte-identical. This verifies
stable document placement; the existing overlaid running chapter label
remains partly beneath visible chrome, as in the baseline. It does not claim every line
of document content is unobscured while controls are shown.

The authored app toolbar targets remain at least 44 × 44 logical points.
A system-composited sheet can have a smaller reported XCTest screen-coordinate
frame: diagnostic runs measured 42.1227 and 42.7692 points while the source's
minimum remained 44. Apple's [XCUIElement frame contract](https://developer.apple.com/documentation/xcuiautomation/xcuielementattributes/frame)
uses screen coordinates. The new regression therefore checks native-sheet
control identity, visibility, containment and real destination/dismissal
behavior separately from retained app toolbar 44 pt assertions. The failed
diagnostics remain recorded; their screenshots are not acceptance. The full
current acceptance and visual evidence are recorded in [VALIDATION.md](VALIDATION.md).

## 6. Reusable component catalog

### Library and navigation

| Component | Anatomy and states | Readr source |
| --- | --- | --- |
| Library shell | Native split navigation. Source list + detail on wide screens; native collapsed navigation on compact. Search and import remain reachable. | `Views/Library/LibraryShellView.swift` |
| Sidebar row | Quiet text, optional faint count; selected row paper fill and stronger ink. iOS uses native List selection with SF Symbols. | `LibraryShellView.swift` |
| Sidebar footer | Top hairline, current provider line, subordinate status/detail, chevron; whole footer opens settings. | `LibraryShellView.swift` |
| Content header | Serif title, spacer, sort when relevant, settings gear, bordered Import. One visible title. | `HomeView.swift`, `LibraryGridView.swift`, `LibrarySupport.swift` |
| Quiet header button | 12 pt semibold text, 13 horizontal/6 vertical padding, radius 8, elevated fill, hairline border. | `LibrarySupport.swift` |
| Sort affordance | Current sort label + small chevron; native menu/picker. | `LibraryGridView.swift` |
| Cover jacket | Real artwork aspect preserved (reference clamps 0.55–1.0), 6 pt radius, fine edge, soft shadow. Placeholder is flat field with small top rule/title/author. Decorative accessibility. | `BookCoverView.swift` |
| Cover slot | Uniform 2:3 space; jacket rests bottom-leading, never floats centered above caption. | `BookCoverView.Slot` |
| Book caption | Two reserved lines of serif title, one reserved author line. Prevents adjacent progress bars drifting vertically. | `CardCaption`, `LibrarySupport.swift` |
| Book progress | 2 pt rounded ink track, 11 pt caption; reserve caption height when absent. Finished shows full bar. | `LibraryProgressHairline` |
| Resume affordance | Ink-filled capsule with paper text, "Continue", 12 pt semibold, 14 × 6 padding; one book card action. | `ContinueReadingCard`, `HomeView.swift` |
| Format badge | Small bold label, white on black 55% capsule at jacket corner; source has PDF. VReader keeps all formats. | `LibraryGridView.swift` |
| Finished badge | White/green check circle, quiet shadow; text accessibility label. | `LibraryGridView.swift` |
| Book context menu | Native menus with separators and preserved destructive role. | `LibraryGridView.swift` |
| Provider nudge | 12-radius paper card, 16 padding, iris glyph, title/detail, bordered Set Up button. Conditional on real configuration state. | `HomeView.swift` |
| Empty shelf | Fine outlined book motif, serif title, short muted help, working ink CTA; platform-appropriate copy. | `HomeView.swift`, `LibraryGridView.swift` |

### Reading and annotation

| Component | Anatomy and states | Readr source |
| --- | --- | --- |
| Reader chrome | Neutral icons; title/chapter context; contents, bookmark, find, Aa, Listen, Ask, highlights in Readr. Preserve every additional VReader action. | `Views/ReaderView.swift` |
| Reader surface | Paper page; deeper chrome outside scroll column; page modes full-bleed paper. VReader's actual document renderers and text preferences remain intact. | `ReaderView.swift`, `PagedChapterView.swift` |
| Reading measure | Reference scrolling column uses 33 em + 48 pt insets, centered; does not stretch book text across desktop width. | `ReaderView.swift` |
| Footer | Hairline top border, progress track, quiet position/time caption, necessary arrows; source scroll footer height 40/inset 20. | `ReaderView.swift` |
| Contents popover | Toolbar-anchored native panel,300pt width and content-measured height capped420; elevated surface, small section kicker,14.5pt serif chapter/bookmark snippet,14pt hierarchy indentation, active chapter emphasized. | `Reader/ContentsPopover.swift` |
| Bookmark row | Chapter kicker uppercase 10, quote13 serif, separate remove affordance; source snippet in reading order. | `ContentsPopover.swift` |
| Search popover | Toolbar-anchored native panel, minimum320/ideal360pt width and minimum320/ideal400pt height; paper radius8 field within elevated panel;10.5pt chapter label above12.5pt serif snippet, bold match; flat hairline-separated results and quiet empty/no-match states. | `Reader/ReaderSearchPopover.swift` |
| Appearance popover | Serif17 title; grouped uppercase labels with controls; 20 padding, width320 on iPad; measured bottom sheet on iPhone. | `Reader/AppearancePopover.swift` |
| Font stepper | A/A serif buttons split by hairline inside radius8 outline. Keep VReader's existing binding/range. | `AppearancePopover.swift` |
| Theme swatch | 18 pt circle, selected outer 24 pt ink ring, readable accessibility name/selection state. Keep all VReader themes. | `AppearancePopover.swift` |
| Font / voice menu row | Current value preview, chevrons, radius8 border; reference row34 high but touch target must stay adequate. | `AppearancePopover.swift`, `ListenBar.swift` |
| Annotation action bar | Muted marker dots, divider, Note, iris ✦ Ask, Listen, Copy; edit adds removal. Keep VReader's additional actions and all colors. | `Reader/AnnotationMenuView.swift` |
| Marker dot | 19 pt fill, black12% border; selected 25 pt ink ring; touch wrapper44. | `AnnotationMenuView.swift` |
| Note editor | Elevated surface; NOTE kicker; contextual serif italic quote + muted 2 pt rule; paper radius8 editor; Cancel and ink Save. | `Reader/NoteEditor.swift` |
| Highlight list | Search/filter row, cards in reading order, meaningful empty/no-match states. Existing edit/recolor/delete/jump actions remain. | `Notes/AnnotationListView.swift` |
| Highlight card | Paper12 radius + hairline, 3 pt marker rule, serif quote, muted note with ❋, locator and Show in book. Padding16/18. | `AnnotationListView.swift` |
| Inspector | Reference min280/ideal340/max480; Highlights and ✦ Ask tabs with 2 pt selected underline; neutral vs iris semantic selection. | `ReaderView.swift` |
| Listen card | Bottom inset max620, elevated radius16 border/shadow; chapter kicker, serif sentence, hairline progress, speed, previous/play/next, sleep, close. | `Reader/ListenBar.swift` |
| Listening control | Primary play44 circle ink/paper, transport44 touch targets; progress/status/download/error states remain explicit. | `ListenBar.swift` |
| Footnote | Elevated sheet/popover, FOOTNOTE kicker, book text using reader's own style. | `ReaderView.swift` |

The VReader Contents adapter retains its Contents/Bookmarks tabs, count badges,
pinned chapter filter, current-chapter shortcut, bookmark metadata and both
Search escape actions. Its regular panel uses420pt of scrolling space for those
extra controls, with a larger accessibility-size adaptation. The search adapter
retains result grouping/counts, two-line snippets at ordinary sizes and unbounded
snippets at accessibility sizes, query Clear/Cancel, pagination,
error handling and every original FTS5/navigation callback. These intentional
capability/accessibility adaptations do not substitute Readr's search engine.
The deferred Contents-to-Search transition is accepted only after a real native
dismissal and actual successful search on each presentation form.

The annotation adapter now follows the source's content-first card order and
continuous marker spine. VReader's date, kind/color metadata and action accessory
remain in the footer. The explicit Show in book action shares the existing
guarded locator callback, while delete/error overrides retain their original
controls. The AI inspector uses a slim leading caption header instead of a
visible modal navigation bar. A single stable inner navigation owner is retained
to preserve chat draft/focus and child identity across width changes; only its
own bar is hidden. Compact AI sheets retain native principal title and Done.

### AI, forms, utility screens

| Component | Anatomy and states | Readr source |
| --- | --- | --- |
| AI header | Iris ✦ and tracked uppercase title, Done trailing on sheet; one title. | `Design/SheetHeader.swift` |
| Ask container | iPad regular/Mac inspector beside page; iPhone full-height sheet. Conversation scrolls independently of pinned composer. | `Ask/AskPanelView.swift` |
| Context quote | Two-line serif italic muted passage with 2 pt iris leading rule and 10 pt inset. | `AskPanelView.swift` |
| Scope choice | Visible label, native segmented choices, plain-language explanatory text; no silent loss of scope. Preserve VReader boundary policies. | `AskPanelView.swift` |
| Sent question | Trailing-aligned bubble; ink text, iris12% fill, iris22% border, radius14, padding8/12. | `AskPanelView.swift` |
| Answer | Unboxed text on warm chrome; readable paragraphs, serif headings, quoted-source styling, formatted code/list/rules. Preserve VReader Markdown renderer. | `Ask/AnswerMarkdownView.swift` |
| Suggestion chip | Iris text, 10% fill, 25% border, capsule, 5 vertical/11 horizontal padding. | `AskPanelView.swift` |
| Composer | Paper radius9 multiline field (1–4 source lines), hairline border, iris upward-arrow Send; existing VReader Stop/attachments/tools remain. | `AskPanelView.swift` |
| Citation chip | Iris capsule; source locator text, 10% fill, 25% border (60% selected), 4/10 padding. Navigation behavior belongs to VReader. | `AskPanelView.swift` |
| Thinking indicator | Three subdued iris dots; accessible Thinking label; Reduce Motion adaptation required. | `AskPanelView.swift` |
| AI error card | Paper radius12, red border/icon, cause + recovery text, working Retry ink button. | `AskPanelView.swift` |
| Provider card | Elevated radius12 + border, padding15, status dot + title, method badge, configured/active/error state, fields/actions. | `Settings/ProviderSettingsView.swift` |
| Field | Paper radius8 with 1 pt hairline, ink callout text, vertical7/horizontal10 padding. | `ProviderSettingsView.swift` |
| Status/method badge | Caption2 semibold, 2/7 padding, outlined capsule; status uses real semantic text and icon/color. | `ProviderSettingsView.swift` |
| Generic primary CTA | Ink fill with paper text; capsule or radius8–9 according to context. | `HomeView.swift`, `ProviderSettingsView.swift` |
| AI compose CTA | ✦ + white title on iris fill, radius9, 9/15 padding. | `Notes/NotesPanel.swift` |
| Export CTA | Quiet outlined button/menu, muted ink, radius9. All VReader export formats remain. | `NotesPanel.swift` |
| Article/editor composition | AI header; paper reading/editor surface; muted guidance; existing actions in toolbar/overflow when narrow. This is visual precedent, not permission to add/replace an engine. | `Article/ArticleStudioView.swift` |

## 7. VReader-only surfaces

For surfaces with no Readr equivalent, use the same grammar around the existing control structure:

| VReader surface | Visual treatment | Must remain unchanged |
| --- | --- | --- |
| HebrewBooks / OPDS / book sources | Serif source title, quiet search/filter controls, jacket grid or paper list, existing import status | Search/download behavior, source switching, credentials, filtering |
| Collections and book information | Native navigation with warm surfaces, quiet labels, elevated edit groups | Collection CRUD, metadata, cover selection, sharing |
| Advanced reader settings | Grouped paper/elevated sections, readable sans labels, retained native toggles/menus/steppers | Every setting and binding, override/reset semantics |
| AI agent settings and MCP | Warm grouped forms; iris section cues for AI; explicit state/error labels | Runtime availability, tools, server profiles, authentication, permissions and confirmations |
| OCR and semantic models | Warm status cards and real progress indicators with same action hierarchy | Download, cancel, retry, delete, rebuild and actual status wiring |
| Translation and bilingual reading | Themed surrounding toolbar, forms and progress sheets | Engine, languages, mode choices, cache, source text, inline rendering and navigation |
| WebDAV / backup / restore | Quiet native forms and progress/error states | Targets, file formats, credential storage, backup/restore flow, confirmations |
| History and agent source cards | Serif context title/quote, sans status/details, iris only for AI | Provenance, ahead/permission warnings, tap targets and source navigation |

## 8. Verification matrix

The catalog is not evidence that VReader implementation passes. Record actual build/test/screenshot results separately, tied to the branch commit.

| Dimension | Required observation |
| --- | --- |
| Platform layouts | iPhone portrait/landscape; iPad full width and narrow split/Stage Manager; no hidden action, double title, clipped toolbar or forced giant jacket. |
| Appearance | Light and dark; VReader's other themes/preferences preserved; readable content, menus, fields and disabled states. |
| Language | English and Hebrew RTL; semantic leading/trailing; no broken identifiers/URLs; VoiceOver labels remain meaningful. |
| Accessibility | Dynamic Type including large accessibility size, adequate tap targets, selected state conveyed beyond color, Reduce Motion. |
| Library | Existing sort/list/grid/search/collections/source switch/import/context menus all reachable and act on the same book. |
| Reader | Open each available format; return to library; page/chapter navigation; search/TOC/bookmark/highlight/note; settings and saved position after relaunch. |
| AI | Existing chat/provider/sessions/agent/tools/source navigation entry points; streaming/stop/error; permission dialogs; UI checks do not falsely claim live inference validation. |
| Utilities | Translation, speech, downloads, backup/restore and all pre-existing settings menus reachable with their original controls. |
| Code isolation | Review diff to ensure services, models, persistence, readers and feature flags were not removed or substituted. |

## 9. Source map and attribution

All paths above are relative to Readr's repository. Authoritative files audited: `App/Design/Theme.swift`, `SheetHeader.swift`, `Views/BookCoverView.swift`, all four `Views/Library/` files, `ReaderView.swift`, `PDFReaderView.swift`, reader popovers/NoteEditor/ListenBar, notes panels/lists, `Ask/AskPanelView.swift`, `AnswerMarkdownView.swift`, `Settings/ProviderSettingsView.swift`, and `Article/ArticleStudioView.swift`.

Readr's license at the pinned commit is MIT, copyright 2026 Readr contributors. The accompanying `READR_NOTICE.md` retains that notice for the design/source reference. VReader keeps its own name, app identity, engine and repository history.
