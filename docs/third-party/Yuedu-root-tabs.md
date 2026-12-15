# Root navigation

Adapted from [Yuedu-reader](https://github.com/CHANG-JUI-LIN/Yuedu-reader/tree/cba03375ad378a69479ab37d89fd5f88970a0bcc/Targets/Yuedu/SharedApp) under [MPL 2.0](Yuedu-LICENSE.txt).
RootTabCustomization.swift supplies RootTabItem, its default order and symbols.
ContentView.swift supplies the selection-bound TabView and tagged items.
The modified source is vreader/Views/Library/YueduSources/LibraryView+YueduSources.swift in target vreader.

Explore opens Home, Library opens All Books, Sources opens the installed source cards,
OPDS and Nook articles, Settings opens the existing settings stack and Search opens
the library query. The split view and tabs share the VReader sidebar selection.
Only the active route owns the reader path. No Yuedu account, theme or custom tab
ordering data is read. Existing reader and persistence implementations are retained.
