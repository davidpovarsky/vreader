# 0005: Two reading interfaces, chosen in the settings

**Status:** accepted, 2026-12-24, owner request.

- The reader has two sets of bars and panels: **Asufot** (ours, the default) and **Yuedu** (the
  original components of Yuedu-reader, `cba03375`, MPL 2.0). The owner compared both on screen, liked
  parts of each, and wants to decide by using them. If neither wins, the choice simply stays.
- The choice is one app-wide setting, in the app's reading settings and in the reader's appearance
  settings. It changes bars and panels only. Pages, position, highlights, notes, bookmarks, text
  settings, the assistant and every action are shared, so changing it loses nothing.
- Yuedu's bars are drawn once, by `ReaderContainerView`. Each format still owns its progress and
  publishes it (`ReaderProgressFeed`) in place of drawing `ReaderBottomChrome`.
- A page keeps the same room at its bottom in both interfaces, so changing the interface does not
  repaginate a book. Only a scrolling text ends higher under Yuedu's taller bars.

## Differences from Yuedu

- No curl page turn, saved reading styles, book source actions or locked features: the app has
  nothing behind them. Line spacing takes the place of the style menu.
- Page numbers in the contents are a PDF's own, or the positions Readium counts in an EPUB (1,024
  stored bytes each). Pages on screen change with the text size and could not number a contents list.
  Text, Markdown and Kindle books show no numbers.
- The menus for selected text and for a highlight are ours in both interfaces.

## Rejected

- Mixing the two into one interface: the owner would have had to choose before using them.
- A third set with the earlier Readr panels: nobody asked to keep it. It remains in the history.
