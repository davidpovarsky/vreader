# Mounting the original NetNewsWire iOS interface

Assessed 2026-12-21 against tag `iOS-7.4-7252`, commit `01063f3460c07affaf11b7edb1302b6e8e46ada9` (MIT).
Status: **feasible, not started**. The current imitation is hidden from users by
`ArticleInterface.offersNetNewsWire` in `ArticlePreferences.swift`. A device that had chosen it opens Yuedu
and keeps its stored choice.

## What is original today

Only the feed cell, the timeline cell with its layout, and the article CSS. The feeds, timeline and article
screens around them are SwiftUI imitations and should be retired, not extended.

## Original files to mount

| Area | Upstream files | Lines |
|---|---|---:|
| Coordinator and split view | `iOS/SceneCoordinator.swift`, `RootSplitViewController.swift`, `KeyboardManager.swift`, `IconView.swift` | 3,493 |
| Feeds | `iOS/MainFeed/**` (controller 1,529) | 2,437 |
| Timeline | `iOS/MainTimeline/**` (controller 1,868) | 2,977 |
| Article | `iOS/Article/**` (controller 689, `WebViewController` 1,100) | 2,899 |
| Storyboard | `iOS/Base.lproj/Main.storyboard` (57 KB, 9 custom classes) and `Assets.xcassets` | - |
| Shared logic | From `Shared/` (7,456 lines without its rendering folder): smart feeds, tree delegate, timeline fetch and sort, article rendering, themes, icon cache, string formatting, commands | about 3,000 used |

`SceneDelegate` (246 lines) is replaced by a small host container. Settings, Inspector, Add, Account and
widget code stay out, together with the controls that open them.

## Dependencies

| Module | Lines | Decision |
|---|---:|---|
| Articles | 477 | Vendor unchanged |
| RSCore, RSTree | 6,279 | Vendor unchanged |
| RSWeb | 2,436 | Vendor only what the screens call |
| Images | 3,213 | Replace with an adapter over ReaderStore's icons |
| Account | 20,056 | Do **not** vendor. Replace with a small module of the same name |
| ArticlesDatabase, RSDatabase, RSParser | 13,305 | Not needed: reached only through Account |
| SyncDatabase | 387 | Not needed: only the sync account delegates import it |
| ArticleExtractor | 232 | Adapter over ReaderStore extraction |
| ActivityLog, ErrorLog | 949 | Empty stand-ins, or remove the calls |

Vendoring the real Account module would bring a second article database beside ReaderStore. Read and star
state, downloads and positions would then exist twice. That is the main reason to replace it.

## Minimal adapter surface

A module named `Account`, so upstream `import Account` lines stay unchanged:

- `AccountManager.shared`: `activeAccounts`, `existingAccount`, `unreadCount`, `areUnreadCountsInitialized`,
  `lastRefreshCompletedDate`, `fetchArticle`, `repairStatusesIfNeeded` (the seven members the screens call),
  plus refresh.
- One `Account`: `accountID`, `containerID`, `nameForDisplay`, `isActive`, `unreadCount`, `sortedFolders`,
  `existingFeed`, `existingFolder`, `fetchArticles`, `moveFeed`, plus mark, rename and delete.
- `Feed` and `Folder` as reference types with stable identity, and the `Container`, `SidebarItem` and
  `ArticleFetcher` protocols.
- The notifications the screens observe (unread counts, statuses, downloaded articles, children, names, icons),
  posted from ReaderStore changes.

| NetNewsWire | ReaderStore |
|---|---|
| `Article` / `ArticleStatus` | `Article`; writes go to `setRead`, `setStarred` |
| Today, All Unread, Starred | `widgetArticles` filtered as the Yuedu screens do |
| Folder, feed | `feedFolders`, `feeds(inFolder:)`, `moveFeed`, `renameFeed`, `removeFeeds` |
| Reader View | `ensureReaderContent`, `readerContentState` |
| Window scroll position | `articleReadingProgress` (a fraction, so convert at the edge) |

## Risks

1. **Identity.** NetNewsWire compares feeds and folders by object identity. The adapter must keep one object per
   ReaderStore ID, or expansion state, selection and diffable snapshots break.
2. **Change delivery.** ReaderStore is `@Observable`; NetNewsWire expects notifications. A missed one shows
   stale counts. This is the most likely source of defects.
3. **Statuses are shared mutable objects** upstream and value types here. Every write must go through the adapter.
4. **App-wide assumptions.** `AppDefaults` (72 uses), `Assets` (80 uses) and three `appDelegate` uses need
   package-scoped versions. Keyboard commands must not collide with the app's own.
5. **Article page scripts.** The original runs its own JavaScript in the page. The current host rule is no page
   scripts; the originals must stay in an isolated content world.
6. **Hebrew.** Upstream is not translated to Hebrew and its cells use manual frames, so right-to-left needs its
   own pass over cell layout, swipe directions and strings.
7. **Name clashes.** `Feed`, `Article` and `Account` exist on both sides. A separate package target avoids this.

## Staged plan

Each stage builds and is reviewed alone. The interface stays hidden until stage 5.

1. **Adapter.** New target with Articles, RSCore, RSTree and the replacement `Account`. Unit tests for identity,
   counts, read and star writes, move, rename and delete against a temporary ReaderStore.
2. **Feeds.** Storyboard, split view, coordinator and the feeds controller. Check folders, smart feeds, counts,
   swipes, drag and drop.
3. **Timeline.** The timeline controller with real icons and thumbnails, search, mark-above and mark-below, undo.
4. **Article.** Article and web view controllers, themes, find, image viewer, next and previous, reading position.
5. **Host and release.** Way back to the app, add feed, save page, OPML, Hebrew and VoiceOver, UI tests. Then set
   `offersNetNewsWire` to true and delete the imitation screens.

Rough size: about 11,800 lines of original screens, 3,000 of shared logic, 6,800 of unchanged small modules and
1,500 to 2,500 new adapter lines. Stages 1 and 2 decide feasibility in practice: if identity and change delivery
hold for the feeds screen, the rest is mostly mounting.
