# Yuedu root tabs in VReader

[MPL 2.0](Yuedu-LICENSE.txt) applies to the adapted Yuedu files below.
The upstream links pin the reviewed revision. Host paths are relative to
vreader/Views and belong to the vreader application target's Sources phase.

| Upstream | Git blob | Host | Scope |
|---|---|---|---|
| [Targets/Yuedu/SharedApp/ContentView.swift](https://github.com/CHANG-JUI-LIN/Yuedu-reader/blob/cba03375ad378a69479ab37d89fd5f88970a0bcc/Targets/Yuedu/SharedApp/ContentView.swift) | b4fd80c1a0d4c0a5520cca8f91d33932235ce593 | ContentView.swift | Selection binding, visibleTabsTabView, rootTabContent and rootTabItemLabel. Typed Tab replaces tag/tabItem to support TabSection. |
| [Targets/Yuedu/SharedApp/RootTabCustomization.swift](https://github.com/CHANG-JUI-LIN/Yuedu-reader/blob/cba03375ad378a69479ab37d89fd5f88970a0bcc/Targets/Yuedu/SharedApp/RootTabCustomization.swift) | 6424fffbe86bd042f0389666c54ec8abe80283da | Library/YueduSources/RootTabCustomization.swift | RootTabItem, original default order and icons. VReader titles. RSS remains a secondary route. |
| [Targets/Yuedu/iPad/IPadAdaptiveRootTabStyle.swift](https://github.com/CHANG-JUI-LIN/Yuedu-reader/blob/cba03375ad378a69479ab37d89fd5f88970a0bcc/Targets/Yuedu/iPad/IPadAdaptiveRootTabStyle.swift) | fc4a7e158f3a507827bfb754b9f73de1f9d42093 | Library/YueduSources/IPadAdaptiveRootTabStyle.swift | Original sidebarAdaptable modifier. |
| [Modules/SharedUI/Adaptive/RootTabBarVisibility.swift](https://github.com/CHANG-JUI-LIN/Yuedu-reader/blob/cba03375ad378a69479ab37d89fd5f88970a0bcc/Modules/SharedUI/Adaptive/RootTabBarVisibility.swift) | 2f36372f15a9d5c1c4a454164371cc1dc053aced | Library/YueduSources/RootTabBarVisibility.swift | Visibility requests, RootTabBarHider and RootTabSidebarGate with host logger. |
| [Modules/SharedUI/Adaptive/RootTabBarTransitionCover.swift](https://github.com/CHANG-JUI-LIN/Yuedu-reader/blob/cba03375ad378a69479ab37d89fd5f88970a0bcc/Modules/SharedUI/Adaptive/RootTabBarTransitionCover.swift) | 8027a21b290398565a14ad78b41ed57e63def4b3 | Library/YueduSources/RootTabBarTransitionCover.swift | Original transition cover with per-window lifetime. |
| [Modules/SharedUI/Adaptive/SoftScrollEdgeStyle.swift](https://github.com/CHANG-JUI-LIN/Yuedu-reader/blob/cba03375ad378a69479ab37d89fd5f88970a0bcc/Modules/SharedUI/Adaptive/SoftScrollEdgeStyle.swift) | e7d81e5fa6a88a84fa4ed77f9bc96deebd264d06 | Library/YueduSources/HiddenBottomScrollEdge.swift | HiddenBottomScrollEdge excerpt for focused reading. |
| [Modules/SharedUI/Extensions/UITabBarController+Lookup.swift](https://github.com/CHANG-JUI-LIN/Yuedu-reader/blob/cba03375ad378a69479ab37d89fd5f88970a0bcc/Modules/SharedUI/Extensions/UITabBarController+Lookup.swift) | 5988d8b45f7e333a6280e647bb516952dd9d066e | Library/YueduSources/UITabBarController+Lookup.swift | Original UIKit tab controller lookup. |

## Host integration

LibraryView owns one selection, reader path, visibility coordinator, query
history, book anchors, observers and sheet presenters per window. ContentView
maps Yuedu's primary items to Home shelves, the library, connected source
cards, SettingsView and title/author search. Account, theme and subscription
code from the upstream application is outside this adaptation.

ReadrLibrarySidebar.swift supplies data for the four native sidebar-only
TabSections. In compact windows the same commands appear under Browse in
Library and Sources. The five primary tabs keep their original order.
The provider footer reads the active profile and consent. Chat uses the
existing availability check and cached chat view model.

* Library filters LibraryBookItem records. ArticleWorkspace uses Nook's
  ReaderStore and ReaderDetailView. The article count uses the all smart source.
* Highlights & Notes opens ReadrLibraryNotesView and its existing locator path.
* HebrewBooksBrowserView and HomeCatalogBrowserView open transient catalog
  readers. OPDS uses LibraryViewSheets. BookSourceListView provides Legado
  import, editing and search.
* Collections use stored names and counts from PersistenceActor. Management
  opens the existing filter sheet.
* ReaderContainerView and CatalogTransientReaderView request tab and sidebar
  withdrawal through Yuedu's visibility environment. SwiftUI restores the
  chrome when the request ends. Reader engines, signing and storage stay
  outside the navigation layer.

[Apple tab navigation](https://developer.apple.com/documentation/swiftui/enhancing-your-app-content-with-tab-navigation)
describes the native adaptive hierarchy. UI acceptance is tracked separately
from this source map.
